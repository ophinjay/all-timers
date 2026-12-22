import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A selected tile gets an outline, as its colour always stays the same.
ShapeBorder tileShape(double radius, bool? isSelected) =>
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: isSelected ?? false
          ? const BorderSide(color: BlocksColors.ink, width: 3)
          : BorderSide.none,
    );

/// Takes the place of a tile's start button while selecting.
class SelectionMark extends StatelessWidget {
  const SelectionMark({
    super.key,
    required this.isSelected,
    required this.isBusy,
  });

  final bool isSelected;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 56,
      child: Center(
        child: isBusy
            ? const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: BlocksColors.ink,
                ),
              )
            : Semantics(
                checked: isSelected,
                child: Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 34,
                  color: BlocksColors.ink,
                ),
              ),
      ),
    );
  }
}
