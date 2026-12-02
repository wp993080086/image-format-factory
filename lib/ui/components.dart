import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_tokens.dart';

/// 按压缩放：统一所有可点击元素的按压反馈（设计稿 :active scale）。
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.scale = 0.97});

  final Widget child;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: AppTokens.durationFast,
        curve: AppTokens.ease,
        child: widget.child,
      ),
    );
  }
}

/// 统一卡片：1px 描边 + 18px 圆角 + 分层柔和阴影。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppTokens.spaceLg),
    this.tinted = false,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool tinted;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: tinted ? null : AppTokens.surface1,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(
          color: tinted
              ? AppTokens.brandCyan.withValues(alpha: 0.22)
              : AppTokens.line,
        ),
        boxShadow: AppTokens.shadows,
        gradient: tinted
            ? const LinearGradient(
                colors: [AppTokens.tintCyan, AppTokens.tintPurple],
              )
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// 分组标题：小号、大字距、三级文本色。
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.bottom = AppTokens.spaceSm});

  final String text;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: AppTokens.spaceXs,
        top: AppTokens.spaceXs,
        bottom: bottom,
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppTokens.ink3,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

/// 渐变主按钮：品牌渐变 + 内高光 + 光晕，按压回弹。
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.expanded = true,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppTokens.spaceLg,
      vertical: AppTokens.spaceMd + 2,
    ),
  });

  factory GradientButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    bool expanded = true,
    EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
      horizontal: AppTokens.spaceLg,
      vertical: AppTokens.spaceMd + 2,
    ),
  }) {
    return GradientButton(
      key: key,
      onPressed: onPressed,
      expanded: expanded,
      padding: padding,
      child: Row(
        mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          icon,
          const SizedBox(width: AppTokens.spaceSm - 1),
          label,
        ],
      ),
    );
  }

  final VoidCallback? onPressed;
  final Widget child;
  final bool expanded;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    // 以 FilledButton 承载点击与语义（保留 widgetWithText(FilledButton) 测试锚点），
    // 渐变背景交给外层 DecoratedBox 绘制，FilledButton 自身背景透明。
    return PressScale(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: enabled
              ? AppTokens.brandGradient
              : const LinearGradient(
                  colors: [AppTokens.lineStrong, AppTokens.lineStrong],
                ),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: enabled
              ? const Border(top: BorderSide(color: Color(0x47FFFFFF)))
              : null,
          boxShadow: enabled ? AppTokens.glow : null,
        ),
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: AppTokens.ink3,
            shadowColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            padding: padding,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight(650),
              letterSpacing: 0.2,
            ),
          ),
          child: SizedBox(
            width: expanded ? double.infinity : null,
            child: DefaultTextStyle(
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
              child: IconTheme(
                data: const IconThemeData(size: 18, color: Colors.white),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 统一底部面板：白底 + 顶部 1px 描边（裁剪 / 尺寸 / 标注共用）。
class AppPanel extends StatelessWidget {
  const AppPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppTokens.spaceMd),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppTokens.surface1,
        border: Border(top: BorderSide(color: AppTokens.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// 统一空态：图标 + 引导文案 + 主按钮。
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: AppTokens.ink4),
          const SizedBox(height: AppTokens.spaceLg),
          Text(message),
          const SizedBox(height: AppTokens.spaceLg),
          GradientButton.icon(
            onPressed: onAction,
            icon: const Icon(Icons.file_open),
            label: Text(actionLabel),
            expanded: false,
          ),
        ],
      ),
    );
  }
}

/// 统一处理中态：线性进度 + 阶段文案，不使用无限旋转指示器。
class AppBusyState extends StatelessWidget {
  const AppBusyState({super.key, required this.label, this.value});

  final String label;
  final double? value;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 240, child: LinearProgressIndicator(value: value)),
          const SizedBox(height: AppTokens.spaceLg),
          Text(label),
        ],
      ),
    );
  }
}

/// 渐变淡底图标容器：功能入口 / 列表行左侧通用图标。
class AppIconBadge extends StatelessWidget {
  const AppIconBadge(
    this.icon, {
    super.key,
    this.size = 42,
    this.color = AppTokens.brandPurple,
  });

  final IconData icon;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTokens.tintCyan, AppTokens.tintPurple],
        ),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm + 1),
        border: Border.all(color: AppTokens.brandCyan.withValues(alpha: 0.14)),
      ),
      child: Icon(icon, size: size * 0.5, color: color),
    );
  }
}

/// 统一列表行：图标 + 标题/副标题 + 尾部。
class AppListTile extends StatelessWidget {
  const AppListTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.divider = false,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool divider;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      children: [
        AppIconBadge(icon, size: 38, color: iconColor ?? AppTokens.brandPurple),
        const SizedBox(width: AppTokens.spaceMd + 1),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight(620),
                  color: AppTokens.ink1,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(height: AppTokens.spaceXs - 1),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTokens.ink3,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppTokens.spaceSm),
          trailing!,
        ],
      ],
    );
    return Column(
      children: [
        if (onTap != null)
          PressScale(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: AppTokens.spaceMd,
                ),
                child: row,
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTokens.spaceMd),
            child: row,
          ),
        if (divider)
          const Divider(height: 1, color: AppTokens.line, thickness: 1),
      ],
    );
  }
}

/// 统一图片卡片：56×56 缩略图 + 名称/元信息 + 尾部操作。
///
/// 首页导入卡、批量已选列表、格式转换顶部图片信息统一走这里，避免各页
/// 自己拼 ListTile 导致缩略图尺寸、圆角、字重不一致。
class AppImageTile extends StatelessWidget {
  const AppImageTile({
    super.key,
    required this.title,
    required this.subtitle,
    this.previewPng,
    this.onRemove,
    this.trailing,
    this.removeTooltip = '移除图片',
    this.divider = false,
  });

  final Uint8List? previewPng;
  final String title;
  final String subtitle;
  final VoidCallback? onRemove;
  final Widget? trailing;
  final String removeTooltip;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final preview = ClipRRect(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: SizedBox(
        width: 56,
        height: 56,
        child: previewPng == null
            ? Container(
                color: AppTokens.surface2,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.image_outlined,
                  size: 26,
                  color: AppTokens.ink4,
                ),
              )
            : Image.memory(
                previewPng!,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
              ),
      ),
    );

    final action = onRemove != null
        ? IconButton(
            tooltip: removeTooltip,
            icon: const Icon(Icons.delete_outline),
            onPressed: onRemove,
          )
        : trailing;

    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: preview,
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight(620),
              color: AppTokens.ink1,
              letterSpacing: -0.1,
            ),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppTokens.ink3,
              height: 1.45,
            ),
          ),
          trailing: action,
        ),
        if (divider) const Divider(height: 1, color: AppTokens.line),
      ],
    );
  }
}

/// 统一文本输入：点击输入框外部自动失焦，并提供统一失焦回调。
///
/// 尺寸页/裁剪页需要「失焦即提交并钳制」，批量配置需要「失焦即收起键盘」，
/// 都由 [onUnfocused] 承接，页面不再各自重复写 Focus + onTapOutside。
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.inputAction,
    this.onChanged,
    this.onSubmitted,
    this.onUnfocused,
    this.autofocus = false,
    this.enabled = true,
    this.dense = true,
    this.maxLines = 1,
    this.maxLength,
    this.prefixIcon,
    this.suffixIcon,
  }) : assert(
          controller == null || initialValue == null,
          'controller 与 initialValue 不能同时提供',
        );

  final String label;
  final TextEditingController? controller;
  final String? initialValue;
  final FocusNode? focusNode;
  final String? hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? inputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onUnfocused;
  final bool autofocus;
  final bool enabled;
  final bool dense;
  final int maxLines;
  final int? maxLength;
  final Widget? prefixIcon;
  final Widget? suffixIcon;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  FocusNode? _ownedFocus;
  FocusNode? _listeningFocus;
  TextEditingController? _ownedController;
  bool _hadFocus = false;

  FocusNode get _focus => widget.focusNode ?? (_ownedFocus ??= FocusNode());

  TextEditingController? get _controller {
    if (widget.controller != null) return widget.controller;
    if (widget.initialValue == null) return null;
    return _ownedController ??= TextEditingController(text: widget.initialValue);
  }

  @override
  void initState() {
    super.initState();
    _listeningFocus = _focus;
    _listeningFocus!.addListener(_handleFocusChanged);
  }

  @override
  void didUpdateWidget(covariant AppTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      _listeningFocus?.removeListener(_handleFocusChanged);
      _listeningFocus = _focus;
      _listeningFocus!.addListener(_handleFocusChanged);
    }
  }

  void _handleFocusChanged() {
    if (_focus.hasFocus) {
      _hadFocus = true;
      return;
    }
    if (_hadFocus) {
      _hadFocus = false;
      widget.onUnfocused?.call();
    }
  }

  @override
  void dispose() {
    _listeningFocus?.removeListener(_handleFocusChanged);
    _ownedFocus?.dispose();
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.inputFormatters,
      textInputAction: widget.inputAction,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      maxLines: widget.maxLines,
      maxLength: widget.maxLength,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        isDense: widget.dense,
        prefixIcon: widget.prefixIcon,
        suffixIcon: widget.suffixIcon,
      ),
      // 全项目统一：点面板空白、图片画布、AppBar 都会先收起键盘，
      // 页面再通过 onUnfocused 做提交/钳制，不再出现「焦点粘住」。
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    );
  }
}

/// 统一选择字段：标签在输入框上方，选中值独占一行显示框。
///
/// 不用 InputDecoration.labelText 承载「目标格式」这类长标签，避免下拉菜单
/// 展开后和浮动标签、选中值互相遮挡。
class AppSelectField<T> extends StatelessWidget {
  const AppSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTokens.ink3,
            fontWeight: const FontWeight(620),
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: AppTokens.spaceSm),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppTokens.surface2,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm - 1),
            border: Border.all(color: AppTokens.lineStrong),
          ),
          child: DropdownButton<T>(
            value: value,
            items: items,
            onChanged: enabled ? onChanged : null,
            isExpanded: true,
            underline: const SizedBox.shrink(),
            borderRadius: BorderRadius.circular(AppTokens.radiusSm - 1),
            menuMaxHeight: 280,
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.spaceMd + 1,
              vertical: AppTokens.spaceMd - 2,
            ),
            icon: const Icon(
              Icons.expand_more,
              size: 18,
              color: AppTokens.ink3,
            ),
            style: theme.textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}

/// 统一 chip：选中态渐变淡底 + 青色描边。
class AppChoiceChip extends StatelessWidget {
  const AppChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final chipTheme = Theme.of(context).chipTheme;
    final enabled = onSelected != null;
    final textColor = !enabled
        ? AppTokens.ink4
        : selected
            ? Colors.white
            : AppTokens.ink2;
    return PressScale(
      scale: 0.95,
      child: ChipTheme(
        data: chipTheme.copyWith(
          selectedColor: AppTokens.brandPurple,
          side: BorderSide(
            color: enabled && selected
                ? AppTokens.brandPurple
                : AppTokens.lineStrong,
          ),
          labelStyle: TextStyle(
            fontSize: 12.5,
            color: textColor,
            fontWeight: selected ? const FontWeight(650) : FontWeight.w500,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.spaceMd + 1,
            vertical: AppTokens.spaceSm,
          ),
        ),
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          onSelected: onSelected,
          avatar: icon == null ? null : Icon(icon, size: 15),
          showCheckmark: false,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}
