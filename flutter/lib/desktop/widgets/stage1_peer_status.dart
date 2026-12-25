import 'dart:io';

final _ipv4Endpoint = RegExp(r'^(\d{1,3}(?:\.\d{1,3}){3})(?::\d+)?$');
final _ipv6Endpoint = RegExp(r'^\[([a-fA-F0-9:]+)\]:\d+$');
final _ipv6Host = RegExp(r'^(?:[a-fA-F0-9]{1,4}:{1,2})+[a-fA-F0-9]{1,4}$');

// The rendezvous presence result does not describe a literal IP endpoint.
bool isStage1DirectIp(String id) {
  final ipv4 = _ipv4Endpoint.firstMatch(id)?.group(1);
  if (ipv4 != null) {
    return ipv4.split('.').every((octet) => int.parse(octet) <= 255);
  }
  final ipv6 = _ipv6Endpoint.firstMatch(id)?.group(1) ?? id;
  return _ipv6Host.hasMatch(ipv6) &&
      InternetAddress.tryParse(ipv6)?.type == InternetAddressType.IPv6;
}
