import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

// The Windows sidebar uses the five multicolour glyphs from the HTML prototype.
Widget stage1NavIcon(IconData icon, Color fallbackColor) {
  final paths = switch (icon) {
    Icons.desktop_windows_rounded =>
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
    _ => null,
  };
  if (paths == null) {
    return Icon(icon,
        size: 21,
        color: switch (icon) {
          Icons.access_time_filled => const Color(0xff13b7bb),
          Icons.star => const Color(0xffeca52b),
          Icons.explore => const Color(0xff518bea),
          _ => fallbackColor,
        });
  }
  return SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">$paths</svg>',
    width: 23,
    height: 23,
    excludeFromSemantics: true,
  );
}
