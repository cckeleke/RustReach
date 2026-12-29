mod capture;
mod input;
mod peer;

use std::{
    convert::Infallible,
    net::{IpAddr, SocketAddr},
    path::PathBuf,
    sync::Arc,
    time::Duration,
};

use base::config::keys;
use bytes::Bytes;
use cidr_utils::cidr::IpCidr;
use hbb_common::{
    anyhow::Context,
    bail,
    config::{self, Config},
    log, tokio, ResultType,
};
use http_body_util::{BodyExt, Full, Limited};
use hyper::{
    body::Incoming, header, server::conn::http1, service::service_fn, Method, Request, Response,
    StatusCode,
};
use hyper_util::rt::TokioIo;
use tokio::{net::TcpListener, sync::Semaphore, time::timeout};
use tokio_rustls::{
    rustls::{
        pki_types::{CertificateDer, PrivateKeyDer},
        ServerConfig,
    },
    TlsAcceptor,
};
use webrtc::peer_connection::sdp::session_description::RTCSessionDescription;

type Reply = Response<Full<Bytes>>;

pub(crate) struct Settings {
    address: SocketAddr,
    certificate: PathBuf,
    private_key: PathBuf,
}

impl Settings {
    pub(crate) fn parse(args: &[String]) -> ResultType<Self> {
        let [address, certificate, private_key] = args else {
            bail!("Usage: --web-remote <LAN IPv4:port> <certificate.der> <private-key.der>");
        };
        let address = address
            .parse::<SocketAddr>()
            .context("Invalid web remote address")?;
        if !is_local_address(address.ip()) || address.port() == 0 {
            bail!("Web remote requires a specific private or loopback IPv4 address and port");
        }
        Ok(Self {
            address,
            certificate: certificate.into(),
            private_key: private_key.into(),
        })
    }
}

fn is_local_address(ip: IpAddr) -> bool {
    matches!(ip, IpAddr::V4(ip) if ip.is_private() || ip.is_loopback() || ip.is_link_local())
}

pub(crate) fn start(settings: Settings) -> ResultType<()> {
    let certificate = CertificateDer::from(std::fs::read(settings.certificate)?);
    let key = PrivateKeyDer::try_from(std::fs::read(settings.private_key)?)
        .map_err(hbb_common::anyhow::Error::msg)?;
    let tls = ServerConfig::builder_with_provider(Arc::new(
        tokio_rustls::rustls::crypto::ring::default_provider(),
    ))
    .with_safe_default_protocol_versions()?
    .with_no_client_auth()
    .with_single_cert(vec![certificate], key)?;

    // This entry point is called from the synchronous Windows UI bootstrap.
    let runtime = tokio::runtime::Builder::new_multi_thread()
        .enable_all()
        .build()?;
    let listener = {
        let _context = runtime.enter();
        let socket = std::net::TcpListener::bind(settings.address)?;
        socket.set_nonblocking(true)?;
        TcpListener::from_std(socket)?
    };
    std::thread::Builder::new()
        .name("web-remote-listener".into())
        .spawn(move || {
            if let Err(err) = runtime.block_on(serve(listener, TlsAcceptor::from(Arc::new(tls)))) {
                log::error!("Web remote listener stopped: {err}");
            }
        })?;
    Ok(())
}

struct Host {
    authority: String,
    origin: String,
    session: Arc<Semaphore>,
}

async fn serve(listener: TcpListener, acceptor: TlsAcceptor) -> ResultType<()> {
    let address = listener.local_addr()?;
    let authority = if address.port() == 443 {
        address.ip().to_string()
    } else {
        address.to_string()
    };
    let host = Arc::new(Host {
        origin: format!("https://{authority}"),
        authority,
        session: Arc::new(Semaphore::new(1)),
    });
    log::info!("Web remote available at {}", host.origin);
    let connections = Arc::new(Semaphore::new(16));
    loop {
        let (socket, remote) = listener.accept().await?;
        if !is_local_address(remote.ip()) {
            continue;
        }
        let Ok(slot) = connections.clone().try_acquire_owned() else {
            continue;
        };
        let host = host.clone();
        let acceptor = acceptor.clone();
        tokio::spawn(async move {
            let _slot = slot;
            let Ok(Ok(tls)) = timeout(Duration::from_secs(5), acceptor.accept(socket)).await else {
                return;
            };
            let service = service_fn(|request| {
                let host = host.clone();
                async move { Ok::<_, Infallible>(host.request(request, remote.ip()).await) }
            });
            let connection = http1::Builder::new()
                .keep_alive(false)
                .serve_connection(TokioIo::new(tls), service);
            if let Ok(Err(err)) = timeout(Duration::from_secs(70), connection).await {
                log::trace!("Web remote HTTP connection ended: {err}");
            }
        });
    }
}

impl Host {
    async fn request(&self, request: Request<Incoming>, remote: IpAddr) -> Reply {
        if request
            .headers()
            .get(header::HOST)
            .and_then(|host| host.to_str().ok())
            != Some(self.authority.as_str())
        {
            return empty(StatusCode::BAD_REQUEST);
        }
        match (request.method(), request.uri().path()) {
            (&Method::GET, "/") => asset(
                "text/html; charset=utf-8",
                include_bytes!("../../web/index.html"),
            ),
            (&Method::GET, "/style.css") => asset(
                "text/css; charset=utf-8",
                include_bytes!("../../web/style.css"),
            ),
            (&Method::GET, "/main.mjs") => asset(
                "text/javascript; charset=utf-8",
                include_bytes!("../../web/main.mjs"),
            ),
            (&Method::GET, "/peer.mjs") => asset(
                "text/javascript; charset=utf-8",
                include_bytes!("../../web/peer.mjs"),
            ),
            (&Method::GET, "/input.mjs") => asset(
                "text/javascript; charset=utf-8",
                include_bytes!("../../web/input.mjs"),
            ),
            (&Method::POST, "/api/web-remote/session") => self.offer(request, remote).await,
            _ => empty(StatusCode::NOT_FOUND),
        }
    }

    async fn offer(&self, request: Request<Incoming>, remote: IpAddr) -> Reply {
        let headers = request.headers();
        if headers
            .get(header::ORIGIN)
            .and_then(|value| value.to_str().ok())
            != Some(self.origin.as_str())
            || headers
                .get(header::CONTENT_TYPE)
                .and_then(|value| value.to_str().ok())
                != Some("application/json")
        {
            return empty(StatusCode::FORBIDDEN);
        }
        let body = Limited::new(request.into_body(), 64 * 1024);
        let Ok(Ok(body)) = timeout(Duration::from_secs(5), body.collect()).await else {
            return empty(StatusCode::BAD_REQUEST);
        };
        let Ok(offer) = serde_json::from_slice::<RTCSessionDescription>(&body.to_bytes()) else {
            return empty(StatusCode::BAD_REQUEST);
        };
        if offer.sdp_type != webrtc::peer_connection::sdp::sdp_type::RTCSdpType::Offer
            || offer.sdp.is_empty()
        {
            return empty(StatusCode::BAD_REQUEST);
        }
        if !access_allowed(remote) {
            return empty(StatusCode::FORBIDDEN);
        }
        let Ok(slot) = self.session.clone().try_acquire_owned() else {
            return empty(StatusCode::CONFLICT);
        };
        let Ok((true, slot)) = tokio::task::spawn_blocking(move || (approve(remote), slot)).await
        else {
            return empty(StatusCode::FORBIDDEN);
        };
        if !access_allowed(remote) {
            return empty(StatusCode::FORBIDDEN);
        }
        match peer::accept(offer, slot, remote)
            .await
            .and_then(|answer| Ok(serde_json::to_vec(&answer)?))
        {
            Ok(body) => reply(StatusCode::OK, "application/json", Bytes::from(body)),
            Err(err) => {
                log::warn!("Approved web remote session could not start: {err}");
                empty(StatusCode::INTERNAL_SERVER_ERROR)
            }
        }
    }
}

fn access_allowed(remote: IpAddr) -> bool {
    if crate::auth_2fa::get_2fa(None).is_some()
        || Config::get_option(keys::OPTION_APPROVE_MODE) == "password"
        || !Config::get_option(keys::OPTION_ID_WHITELIST)
            .trim()
            .is_empty()
        || config::option2bool(
            keys::OPTION_ALLOW_ONLY_CONN_WINDOW_OPEN,
            &Config::get_option(keys::OPTION_ALLOW_ONLY_CONN_WINDOW_OPEN),
        )
        || Config::get_option("stop-service") == "Y"
    {
        return false;
    }
    let whitelist = Config::get_option(keys::OPTION_WHITELIST);
    let mut entries = whitelist
        .split(',')
        .map(str::trim)
        .filter(|item| !item.is_empty())
        .peekable();
    entries.peek().is_none()
        || entries.any(|item| {
            item.parse::<IpCidr>()
                .map_or(false, |cidr| cidr.contains(remote))
        })
}

fn approve(remote: IpAddr) -> bool {
    use winapi::um::winuser::{
        MessageBoxW, IDYES, MB_DEFBUTTON2, MB_ICONQUESTION, MB_SETFOREGROUND, MB_YESNO,
    };

    let title: Vec<u16> = "RustReach 网页远控 ".encode_utf16().collect();
    let prompt: Vec<u16> = format!(
        "是否允许来自 {remote} 的浏览器查看主屏幕并操作键鼠？
仅批准你当前发起或确认过的连接。 "
    )
    .encode_utf16()
    .collect();
    unsafe {
        MessageBoxW(
            std::ptr::null_mut(),
            prompt.as_ptr(),
            title.as_ptr(),
            MB_YESNO | MB_DEFBUTTON2 | MB_ICONQUESTION | MB_SETFOREGROUND,
        ) == IDYES
    }
}

fn asset(kind: &'static str, body: &'static [u8]) -> Reply {
    reply(StatusCode::OK, kind, Bytes::from_static(body))
}

fn empty(status: StatusCode) -> Reply {
    reply(status, "text/plain; charset=utf-8", Bytes::new())
}

fn reply(status: StatusCode, kind: &'static str, body: Bytes) -> Reply {
    let mut response = Response::new(Full::new(body));
    *response.status_mut() = status;
    let headers = response.headers_mut();
    for (name, value) in [
        ("content-type", kind),
        ("cache-control", "no-store"),
        ("content-security-policy", "default-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'"),
        ("x-content-type-options", "nosniff"),
        ("referrer-policy", "no-referrer"),
    ] {
        headers.insert(name, header::HeaderValue::from_static(value));
    }
    response
}
