/// Checkbox values are real bools while a form is being edited, but come back
/// from SQLite/Firestore as the text 'true'/'false'. Treat both the same.
bool formFlag(Object? value) {
  if (value is bool) return value;
  return value?.toString().trim().toLowerCase() == 'true';
}
