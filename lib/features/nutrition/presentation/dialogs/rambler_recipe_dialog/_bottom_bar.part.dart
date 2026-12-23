part of '../rambler_recipe_dialog.dart';

/// The pinned action: analyse first, then save the ingredients.
extension _RamblerRecipeBottomBar on _RamblerRecipeDialogState {
  Widget _buildBottomBar(HxColors hx) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: _editableItems.isEmpty && _result == null
              ? FilledButton.icon(
                  icon: _isAnalyzing
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: context.hxSwap(
                              Colors.white,
                              (hx) => hx.onPrimary,
                            ),
                          ),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: Text(
                    _isAnalyzing
                        ? 'Analyzing Recipe with AI…'
                        : 'Analyze Recipe with Rambler AI',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: hx.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  onPressed: _isAnalyzing ? null : _analyzeRecipe,
                )
              : FilledButton.icon(
                  icon: _isSaving
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: context.hxSwap(
                              Colors.white,
                              (hx) => hx.onPrimary,
                            ),
                          ),
                        )
                      : const Icon(Icons.check),
                  label: Text(
                    _isSaving
                        ? 'Saving Recipe…'
                        : (widget.existingRecipeId != null
                              ? 'Add ${_editableItems.length} Ingredients to Recipe'
                              : 'Create Recipe (${_editableItems.length} items)'),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: context.hxSwap(
                      Colors.green.shade600,
                      (hx) => hx.success,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  onPressed: _isSaving || _editableItems.isEmpty
                      ? null
                      : _saveAndApply,
                ),
        ),
      ),
    );
  }
}
