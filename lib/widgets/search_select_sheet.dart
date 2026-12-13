import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class SearchSelectOption<T> {
  final T value;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final Color? trailingColor;

  const SearchSelectOption({
    required this.value,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.trailingColor,
  });
}

Future<T?> showSearchSelectSheet<T>(
  BuildContext context, {
  required String title,
  required List<SearchSelectOption<T>> options,
  T? selectedValue,
  String searchHint = 'ابحث بالاسم أو الكود...',
}) async {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _SearchSelectBody<T>(
      title: title,
      options: options,
      selectedValue: selectedValue,
      searchHint: searchHint,
    ),
  );
}

class _SearchSelectBody<T> extends StatefulWidget {
  final String title;
  final List<SearchSelectOption<T>> options;
  final T? selectedValue;
  final String searchHint;

  const _SearchSelectBody({
    required this.title,
    required this.options,
    required this.selectedValue,
    required this.searchHint,
  });

  @override
  State<_SearchSelectBody<T>> createState() => _SearchSelectBodyState<T>();
}

class _SearchSelectBodyState<T> extends State<_SearchSelectBody<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final normQ = normalizeArabic(_query);
    final filtered = normQ.isEmpty
        ? widget.options
        : widget.options.where((o) {
            final hay = normalizeArabic('${o.title} ${o.subtitle ?? ''}');
            return hay.contains(normQ);
          }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (context, scrollController) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 48,
                height: 6,
                decoration: BoxDecoration(
                  color: AppColors.slate200,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate900,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, color: AppColors.slate500),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  autofocus: true,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: widget.searchHint,
                    prefixIcon: const Icon(Icons.search,
                        size: 20, color: AppColors.slate400),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Divider(),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'لا توجد نتائج مطابقة',
                          style: TextStyle(
                              color: AppColors.slate400, fontSize: 13),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        itemCount: filtered.length,
                        separatorBuilder: (context, index) => const Divider(),
                        itemBuilder: (context, index) {
                          final opt = filtered[index];
                          final isSelected = opt.value == widget.selectedValue;
                          return ListTile(
                            selected: isSelected,
                            selectedTileColor: AppColors.brand50,
                            title: Text(
                              opt.title,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isSelected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: isSelected
                                    ? AppColors.brand700
                                    : AppColors.slate900,
                              ),
                            ),
                            subtitle: opt.subtitle != null
                                ? Text(
                                    opt.subtitle!,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.slate500),
                                  )
                                : null,
                            trailing: opt.trailingText != null
                                ? Text(
                                    opt.trailingText!,
                                    style: AppTheme.monoStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: opt.trailingColor ??
                                          AppColors.brand700,
                                    ),
                                  )
                                : (isSelected
                                    ? const Icon(Icons.check,
                                        color: AppColors.brand600, size: 18)
                                    : null),
                            onTap: () => Navigator.of(context).pop(opt.value),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
