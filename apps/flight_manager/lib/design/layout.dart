// SPDX-License-Identifier: CC-BY-NC-4.0
// Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
// Author: Savita Pawar (SVPR94)
// Created: 2026
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'tokens.dart';

/// Below this width the app uses its compact layout: bottom navigation,
/// stacked Fly panels, Plan as a bottom sheet, list → detail for Vehicle and
/// Settings. A phone in portrait.
const compactWidth = 600.0;

/// Below this height a wide layout is "short": a phone in landscape. The dock
/// tightens, the Fly view moves its map tools to the left edge, the Plan tools
/// sit side by side and the instruments use their dense size.
const shortHeight = 560.0;

/// Both limits apply to the laid-out size (after the UI scale) and to the
/// screen's own size (before it): a phone keeps its phone layout when the UI
/// scale makes it look as big as a tablet, and a small window still gets the
/// compact layout when a large UI scale squeezes it.
extension CompactLayout on BuildContext {
  Size get _screen => MediaQuery.sizeOf(this) * UiScale.of(this);

  bool get isCompact => MediaQuery.sizeOf(this).width < compactWidth || _screen.width < compactWidth;

  /// Wide but short: a phone held in landscape.
  bool get isShort => !isCompact && (MediaQuery.sizeOf(this).height < shortHeight || _screen.height < shortHeight);
}

/// Scales the whole UI by [scale] (Settings → General → UI scale).
///
/// The app is laid out in a box of `screen / scale` logical pixels and drawn
/// scaled to the screen, so below 1 everything (text, icons, panels, touch
/// targets) gets smaller and more of the map shows; above 1 it grows.
/// MediaQuery is adjusted to match, so safe areas and the keyboard inset see
/// the scaled size. Map tiles read [UiScale.of] to stay at
/// their physical size, so the map itself does not shrink with the panels.
class UiScaleBox extends StatelessWidget {
  const UiScaleBox({super.key, required this.scale, required this.child});

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if ((scale - 1).abs() < 0.001) return UiScale(scale: 1, child: child);
    final mq = MediaQuery.of(context);
    final size = mq.size / scale;
    return UiScale(
      scale: scale,
      child: MediaQuery(
        data: mq.copyWith(
          size: size,
          devicePixelRatio: mq.devicePixelRatio * scale,
          padding: mq.padding / scale,
          viewPadding: mq.viewPadding / scale,
          viewInsets: mq.viewInsets / scale,
          systemGestureInsets: mq.systemGestureInsets / scale,
        ),
        child: FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.topLeft,
          child: SizedBox(width: size.width, height: size.height, child: child),
        ),
      ),
    );
  }
}

/// The UI scale in effect, for widgets that must stay at physical size.
class UiScale extends InheritedWidget {
  const UiScale({super.key, required this.scale, required super.child});

  final double scale;

  static double of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<UiScale>()?.scale ?? 1;

  @override
  bool updateShouldNotify(UiScale oldWidget) => oldWidget.scale != scale;
}

/// A section list beside its page (wide), or the list, then the page with a
/// back bar (compact). Used by Vehicle and Settings.
class MasterDetail extends StatefulWidget {
  /// The section list, for finding it in tests.
  static const listKey = ValueKey('master-detail-list');

  const MasterDetail({
    super.key,
    required this.title,
    required this.sections,
    required this.selected,
    required this.onSelect,
    required this.detail,
    this.listFooter = const [],
    this.detailScrolls = false,
  });

  final String title;
  final List<(IconData, String)> sections;
  final int selected;
  final ValueChanged<int> onSelect;

  /// The selected section's page.
  final Widget detail;

  /// Extra tiles under the section list (e.g. Exit on a phone).
  final List<Widget> listFooter;

  /// The page scrolls itself (a lazy list); otherwise it is put in a ListView.
  final bool detailScrolls;

  @override
  State<MasterDetail> createState() => _MasterDetailState();
}

class _MasterDetailState extends State<MasterDetail> {
  // Compact only: whether the page (not the list) is showing.
  bool _open = false;

  Widget _list(BuildContext context, {required bool compact}) {
    final p = context.alloy;
    return ListView(
      key: MasterDetail.listKey,
      padding: EdgeInsets.fromLTRB(12, compact ? 16 : 24, 12, 12),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
          child: Text(widget.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
        ),
        for (final (i, (icon, label)) in widget.sections.indexed)
          ListTile(
            dense: !compact,
            selected: !compact && widget.selected == i,
            selectedTileColor: p.accentBg,
            selectedColor: p.accentInk,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Alloy.radiusControl)),
            leading: Icon(icon, size: 18),
            title: Text(label),
            trailing: compact ? Icon(LucideIcons.chevronRight, size: 16, color: p.ink2) : null,
            onTap: () {
              widget.onSelect(i);
              if (compact) setState(() => _open = true);
            },
          ),
        ...widget.listFooter,
      ],
    );
  }

  Widget _page({required bool compact}) => widget.detailScrolls
      ? widget.detail
      : ListView(
          padding: EdgeInsets.all(compact ? 16 : 24),
          children: [ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860), child: widget.detail)],
        );

  @override
  Widget build(BuildContext context) {
    final p = context.alloy;
    // Material, not ColoredBox: list tiles and switches paint their ink on it.
    if (!context.isCompact) {
      return Material(
        color: p.plate,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 230, child: _list(context, compact: false)),
            VerticalDivider(width: 1, color: p.hairline),
            Expanded(child: _page(compact: false)),
          ],
        ),
      );
    }
    if (!_open) {
      return Material(
        color: p.plate,
        child: SafeArea(bottom: false, child: _list(context, compact: true)),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _open = false);
      },
      child: Material(
        color: p.plate,
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(LucideIcons.chevronLeft),
                      tooltip: widget.title,
                      onPressed: () => setState(() => _open = false),
                    ),
                    Expanded(
                      child: Text(
                        widget.sections[widget.selected].$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: p.hairline),
              Expanded(child: _page(compact: true)),
            ],
          ),
        ),
      ),
    );
  }
}
