import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../utils/ingredient_matcher.dart';

/// Text input with case-insensitive ingredient autocomplete.
class IngredientAutocompleteField extends StatefulWidget {
  const IngredientAutocompleteField({
    super.key,
    required this.controller,
    required this.suggestions,
    this.labelText = 'Ingredient name',
    this.hintText = 'e.g. Tomato, Paneer, Eggs',
    this.validator,
    this.onSelected,
  });

  final TextEditingController controller;
  final List<String> suggestions;
  final String labelText;
  final String hintText;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onSelected;

  @override
  State<IngredientAutocompleteField> createState() =>
      _IngredientAutocompleteFieldState();
}

class _IngredientAutocompleteFieldState
    extends State<IngredientAutocompleteField> {
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final dropdownWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 280.0;
        return RawAutocomplete<String>(
          textEditingController: widget.controller,
          focusNode: _focusNode,
          optionsBuilder: (textEditingValue) {
            return IngredientMatcher.filterSuggestions(
              textEditingValue.text,
              widget.suggestions,
            );
          },
          onSelected: (selection) {
            widget.controller.text = selection;
            widget.onSelected?.call(selection);
          },
          fieldViewBuilder: (context, controller, focusNode, onSubmitted) {
            return TextFormField(
              controller: controller,
              focusNode: focusNode,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: widget.labelText,
                hintText: widget.hintText,
              ),
              validator: widget.validator,
              onFieldSubmitted: (_) => onSubmitted(),
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4,
                color: AppTheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: AppTheme.outline),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: 200,
                    maxWidth: dropdownWidth,
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final option = options.elementAt(index);
                      return ListTile(
                        dense: true,
                        title: Text(option),
                        onTap: () => onSelected(option),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
