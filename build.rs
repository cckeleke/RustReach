#[cfg(windows)]
fn build_windows() {
    #[cfg(feature = "vram")]
    {
        let path = "src/server/video_service/qsv.cc";
        let root = std::env::var_os("VCPKG_INSTALLED_ROOT")
            .map(std::path::PathBuf::from)
            .unwrap_or_else(|| {
                std::path::PathBuf::from(std::env::var_os("VCPKG_ROOT").unwrap()).join("installed")
            });
        let arch = match std::env::var("CARGO_CFG_TARGET_ARCH").unwrap().as_str() {
            "x86_64" => "x64",
            "aarch64" => "arm64",
            _ => "x86",
        };
        println!("cargo:rerun-if-changed={path}");
        let mut qsv = cc::Build::new();
        if cfg!(feature = "perf-diagnostics") {
            println!("cargo:rerun-if-changed=src/server/video_service/media_engine.h");
            qsv.define("RR_PERF_TEST", None);
        }
        if cfg!(feature = "single-media") {
            println!("cargo:rerun-if-changed=src/server/video_service/single_mfx.h");
            println!("cargo:rustc-link-lib=static=libmfx");
            qsv.define("RR_SINGLE_MEDIA", None)
                .include(root.join(format!("{arch}-windows-static/include/mfx")));
        }
        qsv.cpp(true)
            .std("c++17")
            .include(root.join(format!("{arch}-windows-static/include")))
            .file(path)
            .compile("rr_qsv");
    }
    let file = "src/platform/windows.cc";
    let file2 = "src/platform/windows_delete_test_cert.cc";
    let mut build = cc::Build::new();
    if !cfg!(feature = "flutter") {
        build.cpp(true).std("c++17").define("RUSTDESK_SCITER", None);
        println!("cargo:rerun-if-changed=flutter/windows/runner/service_control.h");
    }
    println!("cargo:rerun-if-changed=src/platform/explorer_drop.cc");
    println!("cargo:rustc-link-lib=uuid");
    build
        .file(file)
        .file(file2)
        .file("src/platform/explorer_drop.cc")
        .compile("windows");
    println!("cargo:rustc-link-lib=WtsApi32");
    println!("cargo:rerun-if-changed={}", file);
    println!("cargo:rerun-if-changed={}", file2);
}

#[cfg(target_os = "macos")]
fn build_mac() {
    let file = "src/platform/macos.mm";
    let mut b = cc::Build::new();
    if let Ok(os_version::OsVersion::MacOS(v)) = os_version::detect() {
        let v = v.version;
        if v.contains("10.14") {
            b.flag("-DNO_InputMonitoringAuthStatus=1");
        }
    }
    b.flag("-std=c++17").file(file).compile("macos");
    println!("cargo:rerun-if-changed={}", file);
}

#[cfg(all(windows, feature = "inline"))]
fn build_manifest() {
    use std::io::Write;
    if std::env::var("PROFILE").unwrap() == "release" {
        let mut res = winres::WindowsResource::new();
        res.set_icon("res/icon.ico")
            .set_language(winapi::um::winnt::MAKELANGID(
                winapi::um::winnt::LANG_ENGLISH,
                winapi::um::winnt::SUBLANG_ENGLISH_US,
            ))
            .set_manifest_file("res/manifest.xml");
        match res.compile() {
            Err(e) => {
                write!(std::io::stderr(), "{}", e).unwrap();
                std::process::exit(1);
            }
            Ok(_) => {}
        }
    }
}

// bionic only exports getifaddrs()/freeifaddrs() from API 24, while the jniLibs
// are built against the API 21 sysroot (flutter/ndk_*.sh). webrtc-util calls
// them, so without this the android link fails on undefined symbols.
fn build_android_ifaddrs() {
    let file = "src/platform/android_ifaddrs.c";
    cc::Build::new().file(file).compile("android_ifaddrs");
    println!("cargo:rerun-if-changed={}", file);
}

fn install_android_deps() {
    let target_os = std::env::var("CARGO_CFG_TARGET_OS").unwrap();
    if target_os != "android" {
        return;
    }
    let mut target_arch = std::env::var("CARGO_CFG_TARGET_ARCH").unwrap();
    if target_arch == "x86_64" {
        target_arch = "x64".to_owned();
    } else if target_arch == "x86" {
        target_arch = "x86".to_owned();
    } else if target_arch == "aarch64" {
        target_arch = "arm64".to_owned();
    } else {
        target_arch = "arm".to_owned();
    }
    let target = format!("{}-android", target_arch);
    let vcpkg_root = std::env::var("VCPKG_ROOT").unwrap();
    let mut path: std::path::PathBuf = vcpkg_root.into();
    if let Ok(vcpkg_root) = std::env::var("VCPKG_INSTALLED_ROOT") {
        path = vcpkg_root.into();
    } else {
        path.push("installed");
    }
    path.push(target);
    println!(
        "cargo:rustc-link-search={}",
        path.join("lib").to_str().unwrap()
    );
    println!("cargo:rustc-link-lib=ndk_compat");
    println!("cargo:rustc-link-lib=c++");
    println!("cargo:rustc-link-lib=OpenSLES");
}

fn main() {
    #[cfg(windows)]
    println!("cargo:rerun-if-env-changed=RUSTREACH_WINDOWS_BUILD_ID");
    hbb_common::gen_version();
    install_android_deps();
    let target_os = std::env::var("CARGO_CFG_TARGET_OS").unwrap();
    #[cfg(windows)]
    if target_os == "windows" {
        #[cfg(feature = "inline")]
        build_manifest();
        build_windows();
    }
    if target_os == "macos" {
        #[cfg(target_os = "macos")]
        build_mac();
        println!("cargo:rustc-link-lib=framework=ApplicationServices");
    }
    if target_os == "android" {
        build_android_ifaddrs();
    }
    println!("cargo:rerun-if-changed=build.rs");
}
