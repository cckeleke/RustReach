import 'package:dash_chat_2/dash_chat_2.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../mobile/pages/home_page.dart';
import '../../desktop/widgets/stage1_home_style.dart';

enum ChatPageType {
  mobileMain,
  desktopCM,
  desktopRemote,
}

class ChatPage extends StatelessWidget implements PageShape {
  late final ChatModel chatModel;
  final ChatPageType? type;

  ChatPage({ChatModel? chatModel, this.type}) {
    this.chatModel = chatModel ?? gFFI.chatModel;
  }

  @override
  final title = translate("Chat");

  @override
  final icon = unreadTopRightBuilder(gFFI.chatModel.mobileUnreadSum);

  @override
  final appBarActions = [
    PopupMenuButton<MessageKey>(
        tooltip: "",
        icon: unreadTopRightBuilder(gFFI.chatModel.mobileUnreadSum,
            icon: Icon(Icons.group)),
        itemBuilder: (context) {
          // only mobile need [appBarActions], just bind gFFI.chatModel
          final chatModel = gFFI.chatModel;
          return chatModel.messages.entries.map((entry) {
            final key = entry.key;
            final user = entry.value.chatUser;
            final client = gFFI.serverModel.clients
                .firstWhereOrNull((e) => e.id == key.connId);
            final connected =
                gFFI.serverModel.clients.any((e) => e.id == key.connId);
            return PopupMenuItem<MessageKey>(
              child: Row(
                children: [
                  Icon(
                          key.isOut
                              ? Icons.call_made_rounded
                              : Icons.call_received_rounded,
                          color: (isMobile ? Theme.of(context).colorScheme.primary : MyTheme.accent))
                      .marginOnly(right: 6),
                  Text("${user.firstName}   ${user.id}"),
                  if (connected)
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color.fromARGB(255, 46, 205, 139)),
                    ).marginSymmetric(horizontal: 2),
                  if (client != null)
                    unreadMessageCountBuilder(client.unreadChatMessageCount)
                        .marginOnly(left: 4)
                ],
              ),
              value: key,
            );
          }).toList();
        },
        onSelected: (key) {
          gFFI.chatModel.changeCurrentKey(key);
        })
  ];

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: chatModel,
      child: Container(
        color: isDesktop && !isWeb
            ? Stage1HomeStyle.canvas(context)
            : Theme.of(context).scaffoldBackgroundColor,
        child: Consumer<ChatModel>(
          builder: (context, chatModel, child) {
            final readOnly = type == ChatPageType.mobileMain &&
                    (chatModel.currentKey.connId == ChatModel.clientModeID ||
                        gFFI.serverModel.clients.every((e) =>
                            e.id != chatModel.currentKey.connId ||
                            chatModel.currentUser == null)) ||
                type == ChatPageType.desktopCM &&
                    gFFI.serverModel.clients
                            .firstWhereOrNull(
                                (e) => e.id == chatModel.currentKey.connId)
                            ?.disconnected ==
                        true;
            return Stack(
              children: [
                LayoutBuilder(builder: (context, constraints) {
                  final brandedChat = isMobile || isWindows && !isWeb &&
                      (type == ChatPageType.desktopCM ||
                          type == ChatPageType.desktopRemote) &&
                      !bind.isIncomingOnly() &&
                      !bind.isOutgoingOnly() &&
                      !bind.isCustomClient();
                  final stage1ChatTheme = Theme.of(context);
                  final stage1OnSurface = stage1ChatTheme
                      .colorScheme.onSurface;
                  final desktopChat = brandedChat && !isMobile;
                  final accent = brandedChat
                      ? stage1ChatTheme.colorScheme.primary : MyTheme.accent;
                  final onAccent = brandedChat
                      ? stage1ChatTheme.colorScheme.onPrimary : Colors.white;
                  final stage1IncomingBubble = desktopChat
                      ? Stage1HomeStyle.surface(context)
                      : stage1ChatTheme.colorScheme.surfaceContainerHighest;
                  final chat = DashChat(
                    onSend: chatModel.send,
                    currentUser: chatModel.me,
                    messages: chatModel
                            .messages[chatModel.currentKey]?.chatMessages ??
                        [],
                    readOnly: readOnly,
                    inputOptions: InputOptions(
                      focusNode: chatModel.inputNode,
                      textController: chatModel.textController,
                      inputTextStyle: TextStyle(
                          fontSize: 14,
                          color: Theme.of(context).textTheme.titleLarge?.color),
                      inputDecoration: InputDecoration(
                        isDense: true,
                        hintText: translate('Write a message'),
                        filled: true,
                        fillColor: brandedChat
                            ? stage1ChatTheme.colorScheme.surface
                            : Theme.of(context).colorScheme.background,
                        contentPadding: brandedChat
                            ? const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              )
                            : const EdgeInsets.all(10),
                        enabledBorder: desktopChat
                            ? stage1ChatTheme.inputDecorationTheme.enabledBorder
                            : brandedChat
                            ? OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(
                                  color: stage1OnSurface.withOpacity(0.28),
                                ),
                              )
                            : null,
                        focusedBorder: desktopChat
                            ? stage1ChatTheme.inputDecorationTheme.focusedBorder
                            : brandedChat
                            ? OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(
                                  color: accent,
                                  width: 2,
                                ),
                              )
                            : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10.0),
                          borderSide: brandedChat
                              ? BorderSide.none
                              : const BorderSide(
                                  width: 1,
                                  style: BorderStyle.solid,
                                ),
                        ),
                      ),
                      sendButtonBuilder: (send) => defaultSendButton(
                        padding:
                            EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                        color: accent,
                        icon: Icons.send_rounded,
                      )(chatModel.isConnManager
                          ? () => chatModel.checkSend(send)
                          : send),
                    ),
                    messageOptions: MessageOptions(
                      showOtherUsersAvatar: false,
                      showOtherUsersName: false,
                      textColor: brandedChat ? stage1OnSurface : Colors.white,
                      maxWidth: constraints.maxWidth *
                          (brandedChat && constraints.maxWidth < 360
                              ? 0.88
                              : 0.7),
                      messageTextBuilder: (message, _, __) {
                        final isOwnMessage = desktopChat
                            ? message.user.id == chatModel.me.id
                            : message.user.id.isBlank!;
                        return Column(
                          crossAxisAlignment: isOwnMessage
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              message.text,
                              softWrap: true,
                              style: TextStyle(
                                color: isOwnMessage
                                    ? onAccent
                                    : (brandedChat
                                        ? stage1OnSurface
                                        : Colors.white),
                              ),
                            ),
                            Text(
                              "${message.createdAt.hour}:${message.createdAt.minute.toString().padLeft(2, '0')}",
                              style: TextStyle(
                                color: isOwnMessage
                                    ? (desktopChat ? onAccent.withOpacity(.84) : onAccent)
                                    : (brandedChat
                                        ? stage1OnSurface
                                        : Colors.white),
                                fontSize: brandedChat ? 11 : 8,
                              ),
                            ).marginOnly(top: 3),
                          ],
                        );
                      },
                      messageDecorationBuilder:
                          (message, previousMessage, nextMessage) {
                        final isOwnMessage = desktopChat
                            ? message.user.id == chatModel.me.id
                            : message.user.id.isBlank!;
                        return defaultMessageDecoration(
                          color: isOwnMessage ? accent
                              : brandedChat ? stage1IncomingBubble : Colors.blueGrey,
                          borderTopLeft: 8,
                          borderTopRight: 8,
                          borderBottomRight: isOwnMessage ? 2 : 8,
                          borderBottomLeft: isOwnMessage ? 8 : 2,
                        );
                      },
                    ),
                  ).workaroundFreezeLinuxMint();
                  return SelectionArea(child: chat);
                }),
              ],
            ).paddingOnly(bottom: 8);
          },
        ),
      ),
    );
  }
}
