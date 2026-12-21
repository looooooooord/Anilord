/// Hides most of an address for the profile row.
///
/// The first three characters of the local part stay, the rest is replaced by
/// a fixed mask, and the domain stays readable:
/// `someone@mail.com` becomes `som************@mail.com`.
String maskEmail(String email) {
  final String value = email.trim();
  final int at = value.lastIndexOf('@');
  if (at <= 0) return value;
  final String local = value.substring(0, at);
  final String domain = value.substring(at);
  final int keep = local.length <= 3 ? 1 : 3;
  return '${local.substring(0, keep)}${'*' * 12}$domain';
}
