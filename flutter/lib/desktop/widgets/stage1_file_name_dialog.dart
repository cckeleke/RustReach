import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';

CustomAlertDialog stage1FileNameDialog({
  required BuildContext context,
  required TextEditingController controller,
  required String? errorText,
  required VoidCallback onSubmit,
  required VoidCallback onCancel,
  String? originalName,
}) {
  final create = originalName == null;
  final title = translate(create ? 'Create Folder' : 'Rename');
  return CustomAlertDialog(
    title: Row(children: [
      Expanded(child: Text(title)),
      IconButton(
          tooltip: translate('Close'),
          onPressed: onCancel,
          icon: const Icon(Icons.close, size: 18),
          constraints: const BoxConstraints.tightFor(width: 36, height: 36)),
    ]),
    content: SizedBox(
      width: 347,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!create)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Tooltip(
                message: originalName,
                child: Text(originalName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall),
              ),
            ),
          TextFormField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText:
                  translate(create ? 'Please enter the folder name' : 'Name'),
              errorText: errorText,
              errorMaxLines: 3,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            ),
          ),
        ],
      ),
    ),
    actions: [
      OutlinedButton(onPressed: onCancel, child: Text(translate('Cancel'))),
      ElevatedButton(
          onPressed: onSubmit,
          child: Text(create ? translate('OK') : translate('Save'))),
    ],
    onSubmit: onSubmit,
    onCancel: onCancel,
  );
}
