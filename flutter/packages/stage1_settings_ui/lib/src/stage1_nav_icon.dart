import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

// Flat, layered glyphs shared by Windows navigation and file actions.
Widget stage1NavIcon(IconData icon, Color fallbackColor, {double? size}) {
  final paths = switch (icon) {
    Icons.computer_rounded =>
      '<rect x="3" y="3" width="18" height="15" rx="2.5" fill="#5964e7"/>'
          '<path fill="#a5d8ff" d="M5 5h14v11H5z"/>'
          '<path fill="#7291fa" d="M5 14Q14 12 19 6v10H5z"/>'
          '<path fill="#899bcd" d="M1 18h22v1q0 2-2 2H3q-2 0-2-2z"/>',
    Icons.desktop_windows_outlined || Icons.desktop_windows_rounded =>
      '<path fill="#8396cc" d="M10 15h4v5h4v1H6v-1h4z"/>'
          '<rect x="1" y="3" width="22" height="15" rx="3" fill="#5964e7"/>'
          '<rect x="3" y="5" width="18" height="10.5" rx="1.4" fill="#92ccff"/>'
          '<path fill="#6385fa" d="M3 14q10-1 18-9v10.5H3Z"/>',
    Icons.access_time_rounded => '<circle cx="12" cy="12" r="10" fill="#32b6c1"/>'
        '<circle cx="12" cy="12" r="8" fill="#aff3ea"/>'
        '<path d="M12 6v7l4 2" fill="none" stroke="#198297" stroke-width="2" stroke-linecap="round"/>',
    Icons.folder_rounded =>
      '<path fill="#ec962a" d="M1 6q0-2 2-2h6l3 3h9q2 0 2 2v9H1z"/>'
          '<rect x="3" y="8" width="18" height="8" fill="#fff4ca"/>'
          '<rect x="1" y="9" width="22" height="12" rx="2" fill="#ffc24c"/>'
          '<path fill="#ffd460" d="M1 11q0-2 2-2h18q2 0 2 2v1L1 19Z"/>',
    Icons.support_agent_rounded =>
      '<path fill="#835be0" d="M2 5q0-2 2-2h16q2 0 2 2v12q0 2-2 2h-7l-6 4v-4H4q-2 0-2-2Z"/>'
          '<path fill="#b092ff" d="M2 5q0-2 2-2h16q2 0 2 2v2L2 16Z"/>'
          '<path fill="none" stroke="white" stroke-width="2" stroke-linecap="round" d="M8 11h8m-3-3 3 3-3 3"/>',
    Icons.settings_outlined =>
      '<path fill="#7a8bac" d="M10 1h4l1 3 2 1 3-1 2 4-2 2v4l2 2-2 4-3-1-2 1-1 3h-4l-1-3-2-1-3 1-2-4 2-2v-4L2 8l2-4 3 1 2-1z"/>'
          '<circle fill="#c7daff" cx="12" cy="12" r="6"/>'
          '<circle fill="#488af4" cx="12" cy="12" r="4"/>',
    Icons.install_desktop_rounded || Icons.system_update_alt_rounded =>
      '<rect x="2" y="4" width="20" height="14" rx="3" fill="#6674e5"/>'
          '<rect x="4" y="6" width="16" height="10" rx="1" fill="#b4d9ff"/>'
          '<path fill="#677da9" d="M10 17h4v3h4v2H6v-2h4z"/>'
          '<path d="M12 3v8m-3-3 3 3 3-3" fill="none" stroke="#3747a9" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
    Icons.home_rounded =>
      '<path fill="#5964e7" d="M2 10 12 2l10 8-2 2-1-1v10H5V11l-1 1z"/>'
          '<path fill="#a6b5ff" d="M7 11h10v8H7z"/>'
          '<path fill="#687deb" d="M11 14h3v7h-3z"/>',
    Icons.create_new_folder_rounded =>
      '<path fill="#d78921" d="M2 7a2 2 0 0 1 2-2h5l2 2h9a2 2 0 0 1 2 2v10H2z"/>'
          '<rect x="2" y="9" width="20" height="11" rx="2" fill="#ffc24c"/>'
          '<path d="M12 11v7m-3.5-3.5h7" fill="none" stroke="#754210" stroke-width="1.8" stroke-linecap="round"/>',
    Icons.delete_outline_rounded =>
      '<path fill="#df5068" d="M5 8h14l-1 12a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2z"/>'
          '<path fill="#ffadb8" d="M7 10h10l-1 9H8z"/>'
          '<path d="M4 6h16M9 6V4h6v2" fill="none" stroke="#c73554" stroke-width="2" stroke-linecap="round"/>',
    Icons.more_horiz_rounded =>
      '<rect x="2" y="4" width="20" height="16" rx="5" fill="#bfc9ff"/>'
          '<circle cx="7" cy="12" r="1.55" fill="#484dc0"/>'
          '<circle cx="12" cy="12" r="1.55" fill="#484dc0"/>'
          '<circle cx="17" cy="12" r="1.55" fill="#484dc0"/>',
    Icons.arrow_back_rounded =>
      '<circle cx="12" cy="12" r="10" fill="#b8caff"/>'
          '<path d="M15 12H8m4-4-4 4 4 4" fill="none" stroke="#3c51bb" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
    Icons.arrow_upward_rounded =>
      '<circle cx="12" cy="12" r="10" fill="#b8caff"/>'
          '<path d="M12 16V8m-4 4 4-4 4 4" fill="none" stroke="#3c51bb" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
    Icons.search_rounded =>
      '<circle cx="10" cy="10" r="6" fill="#a4deef" stroke="#367eae" stroke-width="2"/>'
          '<path d="m15 15 5 5" stroke="#536cce" stroke-width="3" stroke-linecap="round"/>',
    Icons.refresh_rounded =>
      '<circle cx="12" cy="12" r="10" fill="#b1e8dc"/>'
          '<path d="M17 10a5.5 5.5 0 1 0 0 5m0-9v4h-4" fill="none" stroke="#16786f" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
    Icons.close_rounded =>
      '<circle cx="12" cy="12" r="10" fill="#f8c1ca"/>'
          '<path d="m9 9 6 6m0-6-6 6" stroke="#b83151" stroke-width="2" stroke-linecap="round"/>',
    Icons.play_arrow_outlined =>
      '<circle cx="12" cy="12" r="10" fill="#b8ebce"/>'
          '<path fill="#237b57" d="M9 7v10l8-5z"/>',
    _ => null,
  };
  if (paths == null) {
    return Icon(icon,
        size: size ?? 21,
        color: switch (icon) {
          Icons.access_time_filled => const Color(0xff13b7bb),
          Icons.star => const Color(0xffeca52b),
          Icons.explore => const Color(0xff518bea),
          _ => fallbackColor,
        });
  }
  return SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">$paths</svg>',
    width: size ?? 23,
    height: size ?? 23,
    excludeFromSemantics: true,
  );
}
