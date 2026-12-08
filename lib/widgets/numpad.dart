import 'package:flutter/material.dart';

class NumPad extends StatelessWidget {
  final ValueChanged<String> onKeyTap;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final VoidCallback onConfirm;
  final bool isSubmitting;

  const NumPad({
    super.key,
    required this.onKeyTap,
    required this.onBackspace,
    required this.onClear,
    required this.onConfirm,
    this.isSubmitting = false,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxHeight = constraints.maxHeight;
        final isCompact = maxHeight.isFinite && maxHeight < 260;
        final verticalPadding = isCompact ? 4.0 : 6.0;
        final rowSpacing = isCompact ? 4.0 : 6.0;
        final availableHeight =
            maxHeight - verticalPadding * 2 - rowSpacing * 4;
        // 严格不超过单行实际可用高度，避免在窄高/大缩放屏幕上底部“确认记账”行溢出被导航栏遮挡
        final rawButtonHeight =
            availableHeight.isFinite ? availableHeight / 5 : 56.0;
        final buttonHeight = rawButtonHeight.isFinite
            ? rawButtonHeight.clamp(28.0, 76.0)
            : 56.0;
        final numberFontSize = (buttonHeight * 0.54).clamp(18.0, 36.0);
        final actionFontSize = (buttonHeight * 0.36).clamp(14.0, 23.0);

        return Container(
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: verticalPadding,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  _buildKey('1', buttonHeight, numberFontSize),
                  _buildKey('2', buttonHeight, numberFontSize),
                  _buildKey('3', buttonHeight, numberFontSize),
                ],
              ),
              SizedBox(height: rowSpacing),
              Row(
                children: [
                  _buildKey('4', buttonHeight, numberFontSize),
                  _buildKey('5', buttonHeight, numberFontSize),
                  _buildKey('6', buttonHeight, numberFontSize),
                ],
              ),
              SizedBox(height: rowSpacing),
              Row(
                children: [
                  _buildKey('7', buttonHeight, numberFontSize),
                  _buildKey('8', buttonHeight, numberFontSize),
                  _buildKey('9', buttonHeight, numberFontSize),
                ],
              ),
              SizedBox(height: rowSpacing),
              Row(
                children: [
                  _buildActionKey(
                    label: '退格',
                    icon: Icons.backspace_outlined,
                    color: Colors.amber.shade700,
                    height: buttonHeight,
                    fontSize: actionFontSize,
                    onTap: onBackspace,
                    onLongPress: onClear,
                  ),
                  _buildKey('0', buttonHeight, numberFontSize),
                  _buildKey('.', buttonHeight, numberFontSize),
                ],
              ),
              SizedBox(height: rowSpacing),
              Row(
                children: [
                  _buildActionKey(
                    label: '清零',
                    icon: Icons.delete_sweep_rounded,
                    color: Colors.red.shade600,
                    height: buttonHeight,
                    fontSize: actionFontSize,
                    onTap: onClear,
                    flex: 1,
                  ),
                  _buildActionKey(
                    label: isSubmitting ? '保存中...' : '确认记账',
                    color: isSubmitting ? Colors.green.shade300 : Colors.green,
                    height: buttonHeight,
                    fontSize: actionFontSize + 2,
                    onTap: isSubmitting ? null : onConfirm,
                    flex: 2,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildKey(String number, double height, double fontSize) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          elevation: 2,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => onKeyTap(number),
            child: Container(
              height: height,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300, width: 1.5),
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      number == '.' ? '．' : number,
                      style: TextStyle(
                        fontSize: fontSize,
                        fontWeight: FontWeight.w900,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionKey({
    required String label,
    required Color color,
    required double height,
    required double fontSize,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
    IconData? icon,
    int flex = 1,
  }) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(14),
          elevation: 2,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            onLongPress: onLongPress,
            child: SizedBox(
              height: height,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, color: Colors.white, size: fontSize),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: fontSize,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
