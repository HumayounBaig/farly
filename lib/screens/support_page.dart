import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/farly_colors.dart';
import '../widgets/farly_list.dart';
import '../widgets/site_links.dart';
import '../widgets/storefront.dart';

class SupportPage extends StatefulWidget {
  const SupportPage({super.key, this.coffee});

  /// Test seam; defaults to the App Store storefront check.
  final Future<bool> Function()? coffee;

  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  var _coffee = false;

  @override
  void initState() {
    super.initState();
    (widget.coffee ?? showCoffeeLink)().then((value) {
      if (mounted) setState(() => _coffee = value);
    }, onError: (Object _) {}); // unknown storefront: keep coffee hidden
  }

  Future<void> _open(String url) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {} // no browser or a platform error: same message as below
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $url')),
      );
    }
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(const ClipboardData(text: farlySite));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Link copied')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final apple = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);
    Widget icon(IconData data) => Icon(data, color: FarlyColors.mist);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Support Farly'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Farly is free, open source and has no ads. If it earns a spot on your phone, these help it keep going.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            FarlyListGroup(
              children: [
                if (apple)
                  FarlyListRow(
                    leading: icon(Icons.star_rounded),
                    title: 'Rate Farly',
                    onTap: () => _open(
                      'https://apps.apple.com/app/id6820529147?action=write-review',
                    ),
                  ),
                FarlyListRow(
                  leading: icon(Icons.code_rounded),
                  title: 'Star on GitHub',
                  onTap: () => _open('https://github.com/HumayounBaig/farly'),
                ),
                FarlyListRow(
                  leading: icon(Icons.ios_share_rounded),
                  title: 'Tell a friend',
                  onTap: _copyLink,
                ),
                if (_coffee)
                  FarlyListRow(
                    leading: icon(Icons.coffee_rounded),
                    title: 'Buy me a coffee',
                    onTap: () => _open(
                      'https://humayounbaig.github.io/farly/coffee.html',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
