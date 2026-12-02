import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/farly_colors.dart';

/// Farly's website (GitHub Pages, served from docs/).
const farlySite = 'https://humayounbaig.github.io/farly/';

/// Website, privacy policy, terms and support, opened in the browser.
class SiteLinks extends StatelessWidget {
  const SiteLinks({super.key});

  static const _links = [
    ('Website', ''),
    ('Privacy', 'privacy.html'),
    ('Terms', 'terms.html'),
    ('Support', 'support.html'),
  ];

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: FarlyColors.mist,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        for (final (label, path) in _links)
          TextButton(
            onPressed: () => _open(context, Uri.parse('$farlySite$path')),
            child: Text(label, style: style),
          ),
      ],
    );
  }

  static Future<void> _open(BuildContext context, Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {} // no browser or a platform error: same message as below
    if (!opened && context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Could not open $uri')),
      );
    }
  }
}
