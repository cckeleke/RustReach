// The configuration identifier is independent of Flutter's display label.
const STANDARD_CONFIG_NAME: &str = "RustDesk";

pub(crate) fn is_standard(config_name: &str) -> bool {
    config_name == STANDARD_CONFIG_NAME
}

#[cfg(any(windows, test))]
pub(crate) fn window_title(config_name: &str) -> &str {
    if is_standard(config_name) {
        "RustReach"
    } else {
        config_name
    }
}

#[cfg(any(windows, test))]
pub(crate) fn service_name(config_name: String) -> String {
    if is_standard(&config_name) {
        "RustDesk".into()
    } else {
        config_name
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn standard_identity() {
        assert!(is_standard("RustDesk"));
        assert_eq!(window_title("RustDesk"), "RustReach");
        assert_eq!(service_name("RustDesk".into()), "RustDesk");
    }

    #[test]
    fn custom_identifiers_keep_their_service() {
        for name in ["RustReach", "RustReach-Team"] {
            assert!(!is_standard(name));
            assert_eq!(window_title(name), name);
            assert_eq!(service_name(name.into()), name);
        }
    }
}
