import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../ui_config/ui_config.dart' show UiHideItem, uiHiddenProvider;
import '../common/fade_in.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'empty_actions.dart';
import 'widgets/whale_tail.dart';

/// 当前时间的来源(测试里固定它,让问候语可复现)。
@visibleForTesting
DateTime Function() chatClock = DateTime.now;

/// 问候语:按本地时间。
String greetingFor(DateTime now) {
  final h = now.hour;
  if (h >= 5 && h < 11) return appL10n.viewGreetingMorning;
  if (h >= 11 && h < 13) return appL10n.viewGreetingNoon;
  if (h >= 13 && h < 18) return appL10n.viewGreetingAfternoon;
  if (h >= 18 && h < 23) return appL10n.viewGreetingEvening;
  return appL10n.viewGreetingNight;
}

/// 新对话的空状态:居中偏上,一尾很淡的鲸尾 + 按时段的问候 + 一句短副标题,
/// 下面是几档控件(empty_actions.dart):
///
/// - 主操作至多一个,只在这一屏自己有出路时出现(连不上引擎:「重新连接」);
/// - 同一规格的安静胶囊:工作区胶囊,以及这次对话的选项(文件夹、预设、权限);
/// - 2×2 的建议卡片:带色底的小图标 + 标题 + 一行说明;
/// - 最下面一行小技巧,点一下换下一条。
///
/// 输入条才是这一屏的主角,这里只是安静地递几个起点。
///
/// ```
///                 ⌒)
///               下午好
///           今天想做点什么？
///         ( ▢ 在「dsh-app」中 ⌄ )        ← 断线时这里换成主色「重新连接」
///      ( ⚒ 标准模式 ⌄ ) ( ⛨ 完全权限 ⌄ )
///
///   ┌ ▣ 看看工作区   ┐ ┌ ▣ 写个小脚本    ┐
///   └ 列出文件和项目 ┘ └ 统计词频并跑一次 ┘
///   ┌ ▣ 新建项目     ┐ ┌ ▣ 讲讲 Git      ┐
///   └ Node.js + TS   ┘ └ rebase 和 merge ┘
///    💡 输入 @ 可以引用工作区里的文件…   3/12 ›
/// ```
///
/// 左右与顶栏、输入条一样离屏幕 12,宽屏时与输入条同宽居中;第一次出现时
/// 由上到下依次淡入。连不上引擎时建议、选项和小技巧都收起,只留「重新连接」。
class ChatEmptyState extends StatelessWidget {
  const ChatEmptyState({
    super.key,
    required this.connected,
    this.connecting = false,
    this.starting = false,
    this.tidying = false,
    this.onReconnect,
    this.idle,
    this.now,
    this.workspace,
    this.onWorkspace,
    this.options,
    this.hero,
    this.title,
    this.subtitle,
  });

  final bool connected;
  final bool connecting;

  /// The on-device engine is booting.
  final bool starting;

  /// Booting includes the one-time tidy of plugin files (RuntimeStatus.tidyingFiles).
  final bool tidying;

  /// The engine could not be reached: the one primary pill, 「重新连接」,
  /// where the workspace chip goes; the suggestions fold away.
  final VoidCallback? onReconnect;

  /// 本机 is down and won't come up by itself (not installed, or stopped
  /// with 打开 App 时自动启动 off): the subtitle says so and the one primary
  /// pill fixes it (「安装运行环境」 / 「启动引擎」).
  final ChatIdleAction? idle;

  /// The workspace the new conversation starts in (null: the default).
  final String? workspace;

  /// Switches [workspace].
  final VoidCallback? onWorkspace;

  /// The new conversation's options (folder, preset, permissions), one row of
  /// quiet chips under the workspace chip. Shown only while connected.
  final Widget? options;

  /// Another page's own head (an external agent's mark) in place of the
  /// theme's: shown whatever the theme's hero style, and kept while the pet
  /// is drawn. Null: the theme's whale tail, badge or glyph.
  final Widget? hero;

  /// In place of the greeting (an agent's name).
  final String? title;

  /// In place of the subtitle in every state, shown even where the theme
  /// hides the connected one; empty shows none.
  final String? subtitle;

  /// 测试注入;默认取当前时间。
  final DateTime? now;

  /// Same side margin and width cap as the header pills and the composer.
  static const sideMargin = AppSpace.floatInset;
  static const maxWidth = AppSpace.floatingWidth;

  /// Subtitle → the pill or chip under it.
  static const slotGap = 12.0;

  /// The workspace chip → the options row.
  static const optionsGap = 8.0;

  /// The editorial layout's left line, from the column's edge.
  static const _editorialInset = 12.0;

  static Widget _startAligned(Widget? current, List<Widget> previous) =>
      Stack(alignment: AlignmentDirectional.centerStart, children: [...previous, ?current]);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    final themeStyle = DshThemeStyle.of(context);
    final emptySpec = themeStyle.emptyState;
    final editorial = emptySpec.layout == ThemeEmptyLayout.editorial;
    final compact = emptySpec.layout == ThemeEmptyLayout.compact;
    final textAlign = editorial ? TextAlign.start : TextAlign.center;
    final blockAlign = editorial ? Alignment.centerLeft : Alignment.center;
    final baseGreeting = (compact ? theme.textTheme.headlineMedium! : theme.textTheme.displaySmall!).copyWith(
      color: theme.colorScheme.onSurface,
    );
    final greetingStyle = emptySpec.useReadingFontForGreeting
        ? themeStyle
              .readingTextStyle(baseGreeting)
              .copyWith(fontSize: (compact ? 24 : 32) * themeStyle.typography.headingScale)
        : baseGreeting;
    final effectiveSlotGap = compact ? 10.0 : slotGap;
    final effectiveOptionsGap = compact ? 8.0 : optionsGap;
    final retry = connected ? null : onReconnect;
    final idle = connected || retry != null ? null : this.idle;
    final subtitle =
        this.subtitle ??
        (connected
            ? themeStyle.localized(emptySpec.subtitle) ?? l10n.viewEmptySubtitle
            : retry != null
            ? l10n.commonEngineUnreachable
            : idle != null
            ? idle.message
            : starting
            ? (tidying ? l10n.phoneEngineTidyingFilesEllipsis : l10n.viewEmptyStarting)
            : connecting
            ? l10n.viewEmptyConnecting
            : l10n.viewEmptyDisconnected);

    var order = 0;
    Widget enter(Widget child) => FadeSlideIn(index: order++, child: child);
    // Editorial: everything that reads as text starts on one line, the
    // suggestion cards' own content inset; [hang] is the air a control already
    // carries on that side.
    Widget onLine(Widget child, {double hang = 0}) => editorial
        ? Padding(
            padding: EdgeInsets.only(left: _editorialInset - hang, right: _editorialInset),
            child: child,
          )
        : child;

    // One slot under the subtitle: the primary pill or the workspace chip,
    // the same height, swapped in place.
    final Widget? slot = retry != null
        ? EmptyPrimaryPill(key: const ValueKey('reconnect'), label: l10n.viewEmptyReconnect, onTap: retry)
        : idle != null && idle.label != null && idle.onTap != null
        ? EmptyPrimaryPill(key: ValueKey(idle.label), label: idle.label!, onTap: idle.onTap!)
        : workspace != null && connected
        ? ConstrainedBox(
            key: const ValueKey('workspace'),
            constraints: const BoxConstraints(maxWidth: 280),
            child: QuietChip(
              icon: AppIcons.workspace,
              label: l10n.viewEmptyWorkspace(workspace!),
              trailing: onWorkspace == null ? null : AppIcons.expand,
              onTap: onWorkspace,
              onTapHint: l10n.viewEmptySwitchWorkspace,
            ),
          )
        : null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: sideMargin),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // A page's own head stands where the whale tail does.
              if (hero case final hero?)
                enter(
                  Padding(
                    padding: EdgeInsets.only(bottom: compact ? 8 : 12),
                    child: onLine(Align(alignment: blockAlign, child: hero)),
                  ),
                )
              else if (emptySpec.heroStyle != ThemeHeroStyle.hidden)
                enter(
                  Consumer(
                    builder: (context, ref, _) {
                      final hideWhaleTail = ref.watch(uiHiddenProvider(UiHideItem.whaleTail));
                      final rendersWhaleTail = switch (emptySpec.heroStyle) {
                        ThemeHeroStyle.whale || ThemeHeroStyle.badge => true,
                        ThemeHeroStyle.glyph || ThemeHeroStyle.seal => emptySpec.heroGlyph == null,
                        ThemeHeroStyle.customImage => themeStyle.folderPath == null || emptySpec.heroImage == null,
                        ThemeHeroStyle.hidden => true,
                      };
                      if (hideWhaleTail && rendersWhaleTail) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                          padding: EdgeInsets.only(
                            bottom: compact
                                ? 8
                                : switch (emptySpec.heroStyle) {
                                    ThemeHeroStyle.badge || ThemeHeroStyle.seal => 18,
                                    _ => 12,
                                  },
                          ),
                          child: onLine(
                            Align(
                              alignment: blockAlign,
                              child: _buildHero(
                                context,
                                theme,
                                themeStyle,
                                emptySpec,
                                compact: compact,
                                hideWhaleTail: hideWhaleTail,
                              ),
                            ),
                          ),
                        );
                    },
                  ),
                ),
              enter(
                onLine(
                  Text(
                    title ?? themeStyle.localized(emptySpec.greeting) ?? greetingFor(now ?? chatClock()),
                    textAlign: textAlign,
                    style: greetingStyle,
                  ),
                ),
              ),
              if (subtitle.isNotEmpty && (emptySpec.showConnectedSubtitle || !connected || this.subtitle != null)) ...[
                const SizedBox(height: 4),
                enter(
                  onLine(
                    AnimatedSwitcher(
                      duration: AppMotion.of(context, AppMotion.quick),
                      // The switcher centres its child by default, whatever the text's own alignment.
                      layoutBuilder: editorial ? _startAligned : AnimatedSwitcher.defaultLayoutBuilder,
                      child: Text(
                        subtitle,
                        key: ValueKey(subtitle),
                        textAlign: textAlign,
                        style: theme.textTheme.bodyLarge?.copyWith(color: dsh.textTertiary),
                      ),
                    ),
                  ),
                ),
              ],
              if (slot != null) ...[
                SizedBox(height: effectiveSlotGap),
                enter(
                  onLine(
                    Align(
                      alignment: blockAlign,
                      child: AnimatedSwitcher(
                        duration: AppMotion.of(context, AppMotion.quick),
                        layoutBuilder: editorial ? _startAligned : AnimatedSwitcher.defaultLayoutBuilder,
                        child: slot,
                      ),
                    ),
                  ),
                ),
              ],
              if (connected && options != null) ...[
                SizedBox(height: effectiveOptionsGap),
                // A setup item has no fill: its glyph sits 8 inside its tap area.
                enter(onLine(Align(alignment: blockAlign, child: options!), hang: 8)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHero(
    BuildContext context,
    ThemeData theme,
    DshThemeStyle themeStyle,
    ThemeEmptyStateSpec emptySpec, {
    bool compact = false,
    bool hideWhaleTail = false,
  }) {
    final scheme = theme.colorScheme;
    final scale = emptySpec.heroScale;
    Widget badge() => hideWhaleTail
        ? const SizedBox.shrink()
        : DecoratedBox(
            decoration: ShapeDecoration(
              color: scheme.primaryContainer,
              shape: themeStyle.pack == null ? AppShape.card : themeStyle.cardShape(),
            ),
            child: Padding(
              padding: EdgeInsets.all((compact ? 8 : 10) * scale),
              child: WhaleTail(still: true, height: (compact ? 20 : 26) * scale, color: scheme.primary),
            ),
          );
    final glyph = emptySpec.heroGlyph;
    // Display type carries the pack's heading font, weight and tracking.
    TextStyle glyphStyle(double size, Color color) =>
        theme.textTheme.displaySmall!.copyWith(fontSize: size * scale, height: 1.1, color: color);
    return switch (emptySpec.heroStyle) {
      ThemeHeroStyle.whale => WhaleTail(
        still: true,
        height: (compact ? 30 : 40) * scale,
        // Under a pack the tail takes the pack's colour; lifted on dark, where 0.4 sinks into the page.
        color: themeStyle.pack == null
            ? whaleColorFor(theme.brightness).withValues(alpha: 0.4)
            : scheme.primary.withValues(alpha: theme.brightness == Brightness.dark ? 0.6 : 0.45),
      ),
      ThemeHeroStyle.glyph when glyph != null => Text(glyph, style: glyphStyle(compact ? 32 : 40, scheme.primary)),
      ThemeHeroStyle.seal when glyph != null => Transform.rotate(
        angle: -4 * math.pi / 180,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: scheme.primary,
            shape: themeStyle.shapeFor(const BorderRadius.all(Radius.circular(10))),
          ),
          child: SizedBox.square(
            dimension: (compact ? 44 : 56) * scale,
            child: Padding(
              padding: EdgeInsets.all(8 * scale),
              child: FittedBox(
                child: Text(
                  // Four characters stack two by two, as a seal is cut.
                  glyph.runes.length == 4
                      ? '${String.fromCharCodes(glyph.runes.take(2))}\n${String.fromCharCodes(glyph.runes.skip(2))}'
                      : glyph,
                  textAlign: TextAlign.center,
                  style: glyphStyle(24, scheme.onPrimary),
                ),
              ),
            ),
          ),
        ),
      ),
      ThemeHeroStyle.badge || ThemeHeroStyle.glyph || ThemeHeroStyle.seal => badge(),
      ThemeHeroStyle.customImage =>
        (themeStyle.folderPath != null && emptySpec.heroImage != null)
            ? ClipRRect(
                borderRadius: themeStyle.scaledBorderRadius(AppShape.md),
                child: Image.file(
                  File('${themeStyle.folderPath}/${emptySpec.heroImage}'),
                  key: ValueKey('${themeStyle.folderPath}/${emptySpec.heroImage}#${themeStyle.assetRevision}'),
                  height: (compact ? 48 : 64) * scale,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => badge(),
                ),
              )
            : badge(),
      ThemeHeroStyle.hidden => const SizedBox.shrink(),
    };
  }

}

/// [ChatEmptyState.idle]: what the subtitle says and the pill under it.
class ChatIdleAction {
  const ChatIdleAction({required this.message, this.label, this.onTap});

  final String message;
  final String? label;
  final VoidCallback? onTap;
}
