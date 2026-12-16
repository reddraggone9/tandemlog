import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tandemlog/presentation/tracking_links.dart';

void main() {
  test('tracking parameters leave links; the rest stays as written', () {
    expect(
      withoutTrackingParams(
        'See https://example.com/a?id=7&utm_source=x&UTM_Medium=y#top ok',
      ),
      'See https://example.com/a?id=7#top ok',
    );
    expect(
      withoutTrackingParams('https://example.com/?fbclid=abc&gclid=d'),
      'https://example.com/',
    );
    expect(
      withoutTrackingParams('https://youtu.be/abc?si=xyz&t=42'),
      'https://youtu.be/abc?t=42',
    );
    // `si` is only a share id on the hosts that add one.
    expect(
      withoutTrackingParams('https://example.org/p?si=2'),
      'https://example.org/p?si=2',
    );
    const plain = 'https://example.com/q?a=1&b=%20x';
    expect(withoutTrackingParams(plain), plain);
    expect(withoutTrackingParams('no links here'), 'no links here');
  });

  test('the formatter cleans a paste, not typing or older text', () {
    const f = TrackingLinkFormatter();
    const old = TextEditingValue(
      text: 'old https://e.com/?utm_x=1 | ',
      selection: TextSelection.collapsed(offset: 29),
    );
    const pasted = 'https://e.com/n?utm_source=a&k=2';
    final out = f.formatEditUpdate(
      old,
      const TextEditingValue(
        text: 'old https://e.com/?utm_x=1 | $pasted',
        selection: TextSelection.collapsed(offset: 29 + pasted.length),
      ),
    );
    expect(out.text, 'old https://e.com/?utm_x=1 | https://e.com/n?k=2');
    expect(out.selection.baseOffset, out.text.length);
    final typed = f.formatEditUpdate(
      old,
      const TextEditingValue(
        text: 'old https://e.com/?utm_x=1 | a',
        selection: TextSelection.collapsed(offset: 30),
      ),
    );
    expect(typed.text, 'old https://e.com/?utm_x=1 | a');
  });
}
