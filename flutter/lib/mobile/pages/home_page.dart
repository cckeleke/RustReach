import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/pages/settings_page.dart';
import 'package:flutter_hbb/web/settings_page.dart';
import 'package:stage1_settings_ui/stage1_window_ui.dart';
import '../../common.dart';
import '../../models/platform_model.dart';
import '../../models/state_model.dart';
import 'connection_page.dart';

abstract class PageShape extends Widget {
  final String title = "";
  final Widget icon = Icon(null);
  final List<Widget> appBarActions = [];
}

class HomePage extends StatefulWidget {
  static final homeKey = GlobalKey<HomePageState>();

  HomePage() : super(key: homeKey);

  @override
  HomePageState createState() => HomePageState();
}

class HomePageState extends State<HomePage> {
  bool get isChatPageCurrentTab => false;

  void refreshPages() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final settings = SettingsPage();
    if (bind.isIncomingOnly()) {
      return Scaffold(
        appBar: AppBar(
          title: Text(settings.title),
          actions: settings.appBarActions,
        ),
        body: settings,
      );
    }
    return MobileHomeLayout(
      brand: displayBrandName,
      devices: ConnectionPage(appBarActions: const []),
      settings: settings,
      settingsTitle: settings.title,
      settingsActions: settings.appBarActions,
    );
  }
}

class MobileHomeLayout extends StatefulWidget {
  const MobileHomeLayout({
    super.key,
    required this.brand,
    required this.devices,
    required this.settings,
    required this.settingsTitle,
    required this.settingsActions,
  });

  final String brand;
  final Widget devices;
  final Widget settings;
  final String settingsTitle;
  final List<Widget> settingsActions;

  @override
  State<MobileHomeLayout> createState() => _MobileHomeLayoutState();
}

class _MobileHomeLayoutState extends State<MobileHomeLayout> {
  bool _inSettings = false;

  void _showSettings(bool value) {
    FocusScope.of(context).unfocus();
    setState(() => _inSettings = value);
  }

  @override
  Widget build(BuildContext context) {
    final canvas = Stage1HomeStyle.canvas(context);
    return PopScope(
      canPop: !_inSettings,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _inSettings) _showSettings(false);
      },
      child: Scaffold(
        backgroundColor: canvas,
        appBar: AppBar(
          centerTitle: false,
          automaticallyImplyLeading: false,
          leading: _inSettings
              ? BackButton(onPressed: () => _showSettings(false))
              : null,
          titleSpacing: _inSettings ? 0 : 20,
          backgroundColor: canvas,
          title: _inSettings
              ? Text(widget.settingsTitle)
              : Row(
                  children: [
                    const Stage1BrandMark(size: 30),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.brand,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.3,
                        ),
                      ),
                    ),
                  ],
                ),
          actions: _inSettings
              ? widget.settingsActions
              : [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: IconButton(
                      tooltip: widget.settingsTitle,
                      onPressed: () => _showSettings(true),
                      icon: stage1NavIcon(Icons.settings_outlined,
                          Stage1HomeStyle.accent(context), size: 24),
                    ),
                  ),
                ],
        ),
        body: SafeArea(
          top: false,
          child: IndexedStack(
            index: _inSettings ? 1 : 0,
            children: [widget.devices, widget.settings],
          ),
        ),
      ),
    );
  }
}

class WebHomePage extends StatelessWidget {
  final connectionPage =
      ConnectionPage(appBarActions: <Widget>[const WebSettingsPage()]);

  @override
  Widget build(BuildContext context) {
    stateGlobal.isInMainPage = true;
    handleUnilink(context);
    return Scaffold(
      // backgroundColor: MyTheme.grayBg,
      appBar: AppBar(
        centerTitle: true,
        title: Text("$displayBrandName (Preview)"),
        actions: connectionPage.appBarActions,
      ),
      body: connectionPage,
    );
  }

  handleUnilink(BuildContext context) {
    if (webInitialLink.isEmpty) {
      return;
    }
    final link = webInitialLink;
    webInitialLink = '';
    final splitter = ["/#/", "/#", "#/", "#"];
    var fakelink = '';
    for (var s in splitter) {
      if (link.contains(s)) {
        var list = link.split(s);
        if (list.length < 2 || list[1].isEmpty) {
          return;
        }
        list.removeAt(0);
        fakelink = "rustdesk://${list.join(s)}";
        break;
      }
    }
    if (fakelink.isEmpty) {
      return;
    }
    final uri = Uri.tryParse(fakelink);
    if (uri == null) {
      return;
    }
    final args = urlLinkToCmdArgs(uri);
    if (args == null || args.isEmpty) {
      return;
    }
    bool isFileTransfer = false;
    bool isViewCamera = false;
    bool isTerminal = false;
    String? id;
    String? password;
    var loginMethod = '';
    for (int i = 0; i < args.length; i++) {
      switch (args[i]) {
        case '--connect':
        case '--play':
          id = args[i + 1];
          i++;
          break;
        case '--file-transfer':
          isFileTransfer = true;
          id = args[i + 1];
          i++;
          break;
        case '--view-camera':
          isViewCamera = true;
          id = args[i + 1];
          i++;
          break;
        case '--terminal':
          isTerminal = true;
          id = args[i + 1];
          i++;
          break;
        case '--terminal-admin':
          setEnvTerminalAdmin();
          isTerminal = true;
          id = args[i + 1];
          i++;
          break;
        case '--password':
          password = args[i + 1];
          i++;
          break;
        case '--request-approval':
          loginMethod = 'request-approval';
          break;
        default:
          break;
      }
    }
    if (id != null) {
      connect(context, id,
          isFileTransfer: isFileTransfer,
          isViewCamera: isViewCamera,
          isTerminal: isTerminal,
          loginMethod: loginMethod,
          password: password);
    }
  }
}
