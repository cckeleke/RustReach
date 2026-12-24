import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/server_model.dart';

class IncomingVoiceCallCard extends StatelessWidget {
  const IncomingVoiceCallCard({
    Key? key,
    required this.client,
    required this.keyboardEnabled,
    required this.onAccept,
    required this.onDismiss,
  }) : super(key: key);

  final Client client;
  final bool keyboardEnabled;
  final VoidCallback onAccept;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final peer = client.name.trim().isNotEmpty ? client.name : client.peerId;
    return ExcludeFocus(
      excluding: !keyboardEnabled,
      child: Material(
        key: ValueKey('incoming-voice-call-${client.id}'),
        color: Theme.of(context).colorScheme.surface,
        elevation: 8,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 276,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).colorScheme.outline),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Icon(Icons.call_received,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(translate('Voice call'),
                          style: Theme.of(context).textTheme.titleSmall),
                      Text(peer, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: ElevatedButton.icon(
                    key: ValueKey('incoming-voice-call-accept-${client.id}'),
                    onPressed: onAccept,
                    icon: const Icon(Icons.call_rounded, size: 16),
                    label: Text(translate('Accept'))),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: ValueKey('incoming-voice-call-dismiss-${client.id}'),
                    onPressed: onDismiss,
                    icon: const Icon(Icons.phone_disabled_rounded, size: 16),
                    label: Text(translate('Dismiss'))),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
