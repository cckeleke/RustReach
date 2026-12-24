use super::installer_shell::{get_system_executable, launch_elevated};
use hbb_common::{log, ResultType};
use sha2::{Digest, Sha256};

fn rule_parameters(exe: &str, port: u16) -> String {
    let rule = format!("RustDesk-DirectIP-{:x}", Sha256::digest(exe.to_lowercase()));
    // Pass the executable path as data, not PowerShell syntax.
    let exe = crate::common::encode64(exe);
    format!(concat!(
        r#"-NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; "#,
        "$env:PSModulePath=Join-Path $PSHOME 'Modules'; Import-Module (Join-Path $env:PSModulePath 'NetSecurity\\NetSecurity.psd1'); ",
        "$p=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('{exe}')); ",
        "$r=@{{Name='{rule}';PolicyStore='PersistentStore';Direction='Inbound';Action='Allow';Enabled='True';Profile='Any';",
        "Program=$p;Protocol='TCP';LocalPort={port};RemoteAddress='LocalSubnet';EdgeTraversalPolicy='Block'}}; ",
        "if (Get-NetFirewallRule -PolicyStore PersistentStore -Name '{rule}' -ErrorAction SilentlyContinue) ",
        r#"{{Set-NetFirewallRule @r}} else {{New-NetFirewallRule @r -DisplayName 'RustDesk direct IP (local subnet)' | Out-Null}}""#
    ), exe = exe, rule = rule, port = port)
}

fn authorize(port: u16) -> ResultType<u32> {
    let exe = std::env::current_exe()?;
    let exe = exe
        .to_str()
        .ok_or_else(|| hbb_common::anyhow::anyhow!("Invalid RustDesk executable path"))?;
    let powershell = get_system_executable(r"WindowsPowerShell\v1.0\powershell.exe")?;
    launch_elevated(&powershell, &rule_parameters(exe, port), false)?.wait()
}

// Called from a Dart worker isolate so waiting for UAC cannot block settings.
#[no_mangle]
pub extern "C" fn rustdesk_authorize_direct_ip_firewall(port: u16) -> i32 {
    if port == 0 {
        return 2;
    }
    match authorization_result(authorize(port)) {
        Ok(code) => code,
        Err(err) => {
            log::warn!("Could not authorize local RustDesk direct IP access: {err}");
            2
        }
    }
}

fn authorization_result(result: ResultType<u32>) -> ResultType<i32> {
    match result {
        Ok(0) => Ok(0),
        Ok(code) => hbb_common::bail!("Windows Firewall command exited with status {code}"),
        Err(err)
            if err
                .downcast_ref::<windows::core::Error>()
                .map(|err| err.code().0 as u32)
                == Some(0x8007_04c7) =>
        {
            Ok(1) // HRESULT_FROM_WIN32(ERROR_CANCELLED)
        }
        Err(err) => Err(err),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rule_limits_traffic_and_treats_path_as_data() {
        let path = r"C:\Users\O'Brien & 甲\rustdesk.exe";
        let command = rule_parameters(path, 32118);
        assert!(!command.contains(path));
        assert!(command.contains(&crate::common::encode64(path)));
        for scope in [
            "Direction='Inbound'",
            "Action='Allow'",
            "Program=$p",
            "Protocol='TCP'",
            "LocalPort=32118",
            "RemoteAddress='LocalSubnet'",
            "EdgeTraversalPolicy='Block'",
        ] {
            assert!(command.contains(scope));
        }
    }
}
