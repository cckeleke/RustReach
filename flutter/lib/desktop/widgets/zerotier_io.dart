import 'dart:io';

Future<List<String>> zeroTierAddresses() async {
  final adapters = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
      includeLinkLocal: false);
  return {
    for (final adapter in adapters)
      if (adapter.name.toLowerCase().contains('zerotier'))
        for (final ip in adapter.addresses)
          if (!ip.isLinkLocal && !ip.isLoopback) ip.address
  }.toList()
    ..sort();
}
