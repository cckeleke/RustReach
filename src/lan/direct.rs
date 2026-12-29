//! Short-lived LAN hints, never restored from the on-disk wake-on-LAN cache.
use super::{on_link, HashMap, Ipv4Addr};
use std::{
    sync::Mutex,
    time::{Duration, Instant},
};

static CURRENT: Mutex<Option<Replies>> = Mutex::new(None);

#[cfg(feature = "flutter")]
pub(crate) fn lan_switch_ip(endpoint: &str) -> Option<Ipv4Addr> {
    let ip = endpoint.parse::<Ipv4Addr>().ok().or_else(|| {
        let addr = endpoint.parse::<std::net::SocketAddrV4>().ok()?;
        (addr.port() != 0).then_some(*addr.ip())
    })?;
    (ip.is_private() || ip.is_link_local()).then_some(ip)
}

#[cfg(feature = "flutter")]
fn switch_target(remote: Ipv4Addr, local: Ipv4Addr, networks: &[(Ipv4Addr, Ipv4Addr)]) -> bool {
    (remote.is_private() || remote.is_link_local())
        && !networks.iter().any(|(addr, _)| *addr == remote)
        && networks.iter().any(|&(addr, mask)| {
            let host = u32::from(remote) & !u32::from(mask);
            addr == local && on_link(local, mask, remote) && host != 0 && host != !u32::from(mask)
        })
}

#[cfg(feature = "flutter")]
async fn receiver_ready(addr: std::net::SocketAddr) -> bool {
    use base::message_proto::{message, Message};
    use hbb_common::{protobuf::Message as _, tokio, Stream};
    // Read only the normal greeting. No login, credentials or switch grant.
    tokio::time::timeout(Duration::from_millis(950), async {
        let socket = tokio::net::TcpStream::connect(addr).await.ok()?;
        let local = socket.local_addr().ok()?;
        let mut stream = Stream::from(socket, local);
        stream.set_max_packet_length(4096);
        let bytes = stream.next().await?.ok()?;
        match Message::parse_from_bytes(&bytes).ok()?.union {
            Some(message::Union::Hash(h)) if !h.challenge.is_empty() => Some(()),
            _ => None,
        }
    }).await.ok().flatten().is_some()
}

// Local correlation only. Never register this as a login grant or send it to the peer.
#[cfg(feature = "flutter")]
type ReturnResult = std::sync::Arc<std::sync::OnceLock<bool>>;
#[cfg(feature = "flutter")]
type ReturnMap = HashMap<uuid::Uuid, (Ipv4Addr, ReturnResult)>;
#[cfg(feature = "flutter")]
lazy_static::lazy_static! {
    static ref RETURNS: Mutex<ReturnMap> = Mutex::new(HashMap::new());
}

#[cfg(feature = "flutter")]
pub(crate) struct LanReturn {
    key: uuid::Uuid,
    started: Instant,
    result: ReturnResult,
}

#[cfg(feature = "flutter")]
impl LanReturn {
    fn new(ip: Ipv4Addr) -> Option<Self> {
        let key = uuid::Uuid::new_v4();
        let result = ReturnResult::default();
        RETURNS.lock().ok()?.insert(key, (ip, result.clone()));
        Some(Self { key, started: Instant::now(), result })
    }

    pub(crate) fn poll(&self) -> Option<bool> {
        if self.started.elapsed() >= Duration::from_secs(90) {
            return Some(false);
        }
        self.result.get().copied()
    }
}

#[cfg(feature = "flutter")]
impl Drop for LanReturn {
    fn drop(&mut self) {
        if let Ok(mut map) = RETURNS.lock() {
            map.remove(&self.key);
        }
    }
}

#[cfg(feature = "flutter")]
pub(crate) fn finish_lan_switch(key: &str, id: &str, ok: bool) {
    let (Ok(key), Some(ip)) = (key.parse::<uuid::Uuid>(), lan_switch_ip(id)) else { return };
    if let Ok(mut map) = RETURNS.lock() {
        if map.get(&key).is_some_and(|(expected, _)| ip == *expected) {
            if let Some((_, tx)) = map.remove(&key) {
                let _ = tx.set(ok);
            }
        }
    }
}

#[cfg(all(test, feature = "flutter"))]
#[test]
fn return_requires_matching_local_attempt_and_first_success() {
    let ip = Ipv4Addr::new(192, 168, 1, 2);
    let pending = LanReturn::new(ip).unwrap();
    let key = pending.key.to_string();
    finish_lan_switch(&key, "192.168.1.3", true);
    finish_lan_switch(&uuid::Uuid::new_v4().to_string(), &ip.to_string(), true);
    assert_eq!(pending.poll(), None);
    finish_lan_switch(&key, &ip.to_string(), false);
    finish_lan_switch(&key, &ip.to_string(), true);
    assert_eq!(pending.poll(), Some(false));
    let mut next = LanReturn::new(ip).unwrap();
    finish_lan_switch(&key, &ip.to_string(), true);
    assert_eq!(next.poll(), None);
    finish_lan_switch(&next.key.to_string(), &ip.to_string(), true);
    assert_eq!(next.poll(), Some(true));
    next.started -= Duration::from_secs(91);
    assert_eq!(next.poll(), Some(false));
    let key = next.key;
    drop(next);
    assert!(!RETURNS.lock().unwrap().contains_key(&key));
}

#[cfg(feature = "flutter")]
pub(crate) async fn start_lan_switch(remote: Ipv4Addr, local: std::net::SocketAddr) -> Option<LanReturn> {
    let std::net::IpAddr::V4(local) = hbb_common::try_into_v4(local).ip() else { return None };
    let nets: Vec<_> = default_net::get_interfaces().into_iter()
        .flat_map(|iface| iface.ipv4.into_iter().map(|ip| (ip.addr, ip.netmask))).collect();
    // Only the direct listener's actual source can be called back. The request
    // cannot supply a host, a port, a password or a command-line argument.
    if !switch_target(remote, local, &nets)
        || !receiver_ready((remote, (hbb_common::config::RENDEZVOUS_PORT + 2) as u16).into()).await {
        return None;
    }
    let pending = LanReturn::new(remote)?;
    let marker = format!("lan-return-{}", pending.key);
    crate::run_me(vec!["--connect", &remote.to_string(), "--request-approval",
        "--switch_uuid", &marker]).ok()?;
    Some(pending)
}

struct Replies {
    started: Instant,
    networks: Vec<(Ipv4Addr, Ipv4Addr)>,
    peers: HashMap<String, (String, Vec<Ipv4Addr>)>,
}

pub(super) fn begin_scan() {
    let networks = default_net::get_interfaces()
        .into_iter()
        .flat_map(|iface| iface.ipv4.into_iter().map(|ip| (ip.addr, ip.netmask)))
        .collect();
    *CURRENT.lock().unwrap() = Some(Replies {
        started: Instant::now(),
        networks,
        peers: HashMap::new(),
    });
}

pub(super) fn remember(id: &str, host: &str, ip: Ipv4Addr) {
    if let Some(scan) = CURRENT.lock().unwrap().as_mut() {
        scan.add(id, host, ip);
    }
}

pub(crate) fn recent_addresses(id: &str, host: &str) -> String {
    CURRENT
        .lock()
        .unwrap()
        .as_ref()
        .map(|s| s.addresses(id, host))
        .unwrap_or_default()
}

impl Replies {
    fn add(&mut self, id: &str, host: &str, ip: Ipv4Addr) {
        if !(ip.is_private() || ip.is_link_local())
            || self.networks.iter().any(|(local, _)| *local == ip)
            || !self.networks.iter().any(|&(local, mask)| {
                let bits = u32::from(ip) & !u32::from(mask);
                on_link(local, mask, ip) && bits != 0 && bits != !u32::from(mask)
            })
            || (self.peers.len() >= super::discovery::MAX_PEERS && !self.peers.contains_key(id))
        {
            return;
        }
        let (name, ips) = self
            .peers
            .entry(id.to_owned())
            .or_insert_with(|| (host.to_owned(), vec![]));
        if name != host {
            // Conflicting hostnames for the same ID: offer ID only.
            ips.clear();
            name.clear();
            return;
        }
        if !name.is_empty() && ips.len() < 4 && !ips.contains(&ip) {
            ips.push(ip);
            ips.sort_unstable();
        }
    }

    fn addresses(&self, id: &str, host: &str) -> String {
        if self.started.elapsed() > Duration::from_secs(20) {
            return String::new();
        }
        self.peers
            .get(id)
            .filter(|(name, _)| name == host)
            .map(|(_, ips)| {
                ips.iter()
                    .map(ToString::to_string)
                    .collect::<Vec<_>>()
                    .join(",")
            })
            .unwrap_or_default()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[cfg(feature = "flutter")]
    #[test]
    fn switch_is_limited_to_the_receiving_interface() {
        let local = Ipv4Addr::new(192, 168, 1, 3);
        let other = Ipv4Addr::new(10, 0, 0, 1);
        let nets = [(local, [255,255,255,0].into()), (other, [255,255,255,0].into())];
        assert!(switch_target(lan_switch_ip("192.168.1.2:21118").unwrap(), local, &nets));
        for ip in ["192.168.1.0","192.168.1.3","192.168.1.255","10.0.0.2","127.0.0.1","203.0.113.9"] {
            assert!(!switch_target(ip.parse().unwrap(), local, &nets));
        }
        for id in ["123456", "example.com:21118", "10.1.2.3:0", "127.0.0.1", "203.0.113.1", "10.1.2.3,10.1.2.4"] {
            assert_eq!(lan_switch_ip(id), None);
        }
    }

    #[cfg(feature = "flutter")]
    #[test]
    fn switch_probe_requires_greeting_and_sends_no_login() {
        use base::message_proto::{Hash, Message};
        use hbb_common::{tokio, Stream};
        tokio::runtime::Builder::new_current_thread().enable_all().build().unwrap().block_on(async {
            let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
            let addr = listener.local_addr().unwrap();
            for valid in [true, false] {
                let server = async {
                    let (socket, peer) = listener.accept().await.unwrap();
                    let mut stream = Stream::from(socket, peer);
                    let mut msg = Message::new();
                    if valid {
                        msg.set_hash(Hash { challenge: "sample".into(), ..Default::default() });
                    } else {
                        msg.set_misc(Default::default());
                    }
                    stream.send(&msg).await.unwrap();
                    assert!(stream.next().await.is_none());
                };
                let (ready, ()) = tokio::join!(receiver_ready(addr), server);
                assert_eq!(ready, valid);
            }
            drop(listener);
            assert!(!receiver_ready(addr).await);
        });
    }

    #[test]
    fn only_recent_on_link_replies_match_the_selected_host() {
        let mut scan = Replies {
            started: Instant::now(),
            networks: vec![([10, 1, 2, 3].into(), [255, 255, 255, 0].into())],
            peers: HashMap::new(),
        };
        for addr in [
            "10.1.2.3",
            "10.1.3.4",
            "10.1.2.255",
            "10.1.2.0",
            "127.0.0.1",
            "203.0.113.1",
        ] {
            scan.add("123456", "pc", addr.parse().unwrap());
        }
        assert_eq!(scan.addresses("123456", "pc"), "");
        for addr in ["10.1.2.7", "10.1.2.4", "10.1.2.7"] {
            scan.add("123456", "pc", addr.parse().unwrap());
        }
        assert_eq!(scan.addresses("123456", "pc"), "10.1.2.4,10.1.2.7");
        assert_eq!(scan.addresses("123456", "other"), "");
        scan.add("123456", "other", [10, 1, 2, 9].into());
        assert_eq!(scan.addresses("123456", "pc"), "");
        scan.add("654321", "pc", [10, 1, 2, 9].into());
        scan.started -= Duration::from_secs(21);
        assert_eq!(scan.addresses("654321", "pc"), "");
    }
}
