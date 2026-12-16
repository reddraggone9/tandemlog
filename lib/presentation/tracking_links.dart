import 'package:flutter/services.dart';

/// Query parameters that only track where a link was shared or clicked
/// (campaign tags, ad click ids, share ids); removing them never changes
/// the page a link opens.
const _trackingExact = {
  'fbclid',
  'gclid',
  'dclid',
  'gbraid',
  'wbraid',
  'msclkid',
  'yclid',
  'twclid',
  'ttclid',
  'li_fat_id',
  'mc_cid',
  'mc_eid',
  'igshid',
  'igsh',
  'ref_src',
  'ref_url',
  '_hsenc',
  '_hsmi',
  'mkt_tok',
  'vero_id',
  'oly_anon_id',
  'oly_enc_id',
  'rb_clickid',
  's_cid',
  'spm',
};

/// Share ids that are tracking on these hosts only (`si` elsewhere can be
/// meaningful).
const _shareIdHosts = {
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'music.youtube.com',
  'youtu.be',
  'open.spotify.com',
};

final _link = RegExp(r'''https?://[^\s<>()"'\]\[]+''', caseSensitive: false);

/// [text] with tracking parameters (utm_* and the like) removed from every
/// http(s) link in it (rc.8, request 2026-12-14: strip tracking junk from
/// pasted links in notes: "Yeah."). Everything else stays byte for byte:
/// other parameters keep their order and encoding, the fragment stays.
String withoutTrackingParams(String text) =>
    text.replaceAllMapped(_link, (m) => _clean(m[0]!));

String _clean(String url) {
  final q = url.indexOf('?');
  if (q < 0) return url;
  final hashAt = url.indexOf('#', q);
  final query = url.substring(q + 1, hashAt < 0 ? url.length : hashAt);
  final fragment = hashAt < 0 ? '' : url.substring(hashAt);
  final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  final kept = [
    for (final part in query.split('&'))
      if (part.isNotEmpty && !_tracking(part.split('=').first, host)) part,
  ];
  if (kept.length == query.split('&').where((p) => p.isNotEmpty).length) {
    return url;
  }
  return url.substring(0, q) +
      (kept.isEmpty ? '' : '?${kept.join('&')}') +
      fragment;
}

bool _tracking(String rawKey, String host) {
  final key = Uri.decodeQueryComponent(rawKey).toLowerCase();
  return key.startsWith('utm_') ||
      _trackingExact.contains(key) ||
      (key == 'si' && _shareIdHosts.contains(host));
}

/// Cleans links as they are pasted (an insertion of more than one
/// character): only the inserted text changes, so typing and links already
/// in the field are left alone.
class TrackingLinkFormatter extends TextInputFormatter {
  const TrackingLinkFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final before = oldValue.text, after = newValue.text;
    if (after.length - before.length < 2 || !after.contains('http')) {
      return newValue;
    }
    var start = 0;
    while (start < before.length &&
        start < after.length &&
        before.codeUnitAt(start) == after.codeUnitAt(start)) {
      start++;
    }
    var endOld = before.length, endNew = after.length;
    while (endOld > start &&
        endNew > start &&
        before.codeUnitAt(endOld - 1) == after.codeUnitAt(endNew - 1)) {
      endOld--;
      endNew--;
    }
    final inserted = after.substring(start, endNew);
    final cleaned = withoutTrackingParams(inserted);
    if (cleaned == inserted) return newValue;
    final text = after.substring(0, start) + cleaned + after.substring(endNew);
    final shift = cleaned.length - inserted.length;
    int moved(int offset) => offset >= endNew
        ? offset + shift
        : offset > start + cleaned.length
        ? start + cleaned.length
        : offset;
    return TextEditingValue(
      text: text,
      selection: newValue.selection.copyWith(
        baseOffset: moved(newValue.selection.baseOffset),
        extentOffset: moved(newValue.selection.extentOffset),
      ),
    );
  }
}
