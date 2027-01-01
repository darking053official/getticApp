// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

// ============================================================
// lib/core/message_format.dart
// Mesaj metnindeki hafif biçimlendirmeyi okur (Flutter'dan bağımsız, saf Dart):
//   **kalın**   __kalın__
//   *italik*    _italik_      (alt çizgi kelime içinde vurgu sayılmaz: snake_case korunur)
//   ~~üstü çizik~~
//   `kod`
// Kurallar:
//  - Açılış işareti boşlukla başlayamaz, kapanış işareti boşluktan sonra gelemez.
//  - Kapanışı olmayan işaretler olduğu gibi gösterilir.
//  - Kod içinde başka bir işaret yorumlanmaz; kodun dışında `\` işareti etkisizleştirir.
// ============================================================

/// Bir metin parçasına uygulanabilecek biçimler.
enum MessageStyle { bold, italic, strike, code }

/// Biçimlendirilmiş metnin bir parçası: görünen metin ve üzerine uygulanan biçimler.
class MessageRun {
  final String text;
  final Set<MessageStyle> styles;

  const MessageRun(this.text, [this.styles = const {}]);

  bool get hasStyles => styles.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is MessageRun &&
      other.text == text &&
      other.styles.length == styles.length &&
      other.styles.containsAll(styles);

  @override
  int get hashCode => Object.hash(text, styles.length);

  @override
  String toString() => 'MessageRun("$text", {$styles})';
}

const String _markerChars = r'*_~`\';
final RegExp _alnumRe = RegExp(r'[\p{L}\p{N}]', unicode: true);

bool _isMarkerChar(String c) => _markerChars.contains(c);

bool _isWhitespace(String c) => c.trim().isEmpty;

bool _isAlnum(String c) => _alnumRe.hasMatch(c);

/// Verilen ayraç karakteri ve tekrar sayısı için (biçim, kullanılacak uzunluk).
/// `*` ve `_` için 2 ve üzeri tekrar kalın, 1 tekrar italik demektir;
/// `~` yalnızca 2 ve üzeri tekrarda üstü çizmedir. Tek `~` sıradan karakterdir.
(MessageStyle, int)? _delimiterFor(String ch, int len) {
  switch (ch) {
    case '*':
    case '_':
      return len >= 2 ? (MessageStyle.bold, 2) : (MessageStyle.italic, 1);
    case '~':
      return len >= 2 ? (MessageStyle.strike, 2) : null;
  }
  return null;
}

/// `from` konumundan ileriye, [ch] karakterinden en az [minLen] adet içeren
/// ve geçerli bir kapanış olan ayraç arar. Kod aralıklarının içine bakmaz.
/// Bulamazsa -1.
int _findCloser(String s, int from, String ch, int minLen, bool intrawordDisabled) {
  var j = from;
  final n = s.length;
  while (j < n) {
    final c = s[j];
    if (c == r'\') {
      j += 2;
      continue;
    }
    if (c == '`') {
      final end = s.indexOf('`', j + 1);
      if (end < 0) return -1;
      j = end + 1;
      continue;
    }
    if (c == ch) {
      var len = 1;
      while (j + len < n && s[j + len] == ch) {
        len++;
      }
      if (len >= minLen) {
        final prevOk = j > 0 && !_isWhitespace(s[j - 1]);
        final nextOk = !intrawordDisabled || j + len >= n || !_isAlnum(s[j + len]);
        if (prevOk && nextOk) return j;
      }
      j += len;
      continue;
    }
    j++;
  }
  return -1;
}

/// Açılan ama kapanmayan bir biçimin işaretinin yeri.
class _OpenMarker {
  final int runIndex;
  final int charOffset;
  final int seq;
  final String marker;
  const _OpenMarker(this.runIndex, this.charOffset, this.seq, this.marker);
}

/// Metni biçimlendirilmiş parçalara ayırır. İşaretler metinden çıkarılır;
/// kapanmamış işaretler bulundukları yere geri yazılır.
List<MessageRun> parseMessageFormatting(String input) {
  if (input.isEmpty) return const [];

  final runs = <MessageRun>[];
  final buf = StringBuffer();
  var styles = <MessageStyle>{};
  var inCode = false;
  // Şimdiye kadar yazılmış son görünür karakter (kapanış geçerliliği için).
  String? lastChar;
  final openMarkers = <MessageStyle, _OpenMarker>{};
  var seq = 0;

  void write(String text) {
    buf.write(text);
    if (text.isNotEmpty) lastChar = text[text.length - 1];
  }

  void flush() {
    if (buf.isEmpty) return;
    runs.add(MessageRun(buf.toString(), Set.unmodifiable(styles)));
    buf.clear();
  }

  void open(MessageStyle style, String marker) {
    flush();
    styles = {...styles, style};
    openMarkers[style] = _OpenMarker(runs.length, 0, seq++, marker);
  }

  void close(MessageStyle style) {
    flush();
    styles = {...styles}..remove(style);
    openMarkers.remove(style);
  }

  final n = input.length;
  var i = 0;
  while (i < n) {
    final ch = input[i];

    // Kaçış: \* \_ \~ \` \\ -> tek karakter olarak
    if (ch == r'\' && i + 1 < n && _isMarkerChar(input[i + 1])) {
      write(input[i + 1]);
      i += 2;
      continue;
    }

    if (inCode) {
      if (ch == '`') {
        close(MessageStyle.code);
        inCode = false;
        i++;
        continue;
      }
      write(ch);
      i++;
      continue;
    }

    // Kod başlangıcı: boş olmayan bir kapanış geri tırnak varsa
    if (ch == '`') {
      final close = input.indexOf('`', i + 1);
      if (close > i + 1) {
        open(MessageStyle.code, '`');
        inCode = true;
        i++;
        continue;
      }
      write(ch);
      i++;
      continue;
    }

    if (ch == '*' || ch == '_' || ch == '~') {
      var len = 1;
      while (i + len < n && input[i + len] == ch) {
        len++;
      }
      final delim = _delimiterFor(ch, len);
      if (delim == null) {
        write(ch * len);
        i += len;
        continue;
      }
      final (style, useLen) = delim;
      final marker = ch * useLen;
      final intrawordDisabled = ch == '_';
      final after = i + useLen >= n ? null : input[i + useLen];
      final nextIsWs = after == null || _isWhitespace(after);
      // Closure içinde değiştiği için promote edilmeyen lastChar'ın anlık kopyası.
      final last = lastChar;

      if (styles.contains(style)) {
        // Kapanış: önceki görünür karakter boşluk olmamalı;
        // '_' için ayrıca sonraki karakter harf/rakam olmamalı.
        final closerOk = last != null &&
            !_isWhitespace(last) &&
            (!intrawordDisabled || after == null || !_isAlnum(after));
        if (closerOk) {
          close(style);
          i += useLen;
          continue;
        }
        write(ch * len);
        i += len;
        continue;
      }

      // Açılış: sonra boşluk gelmemeli; '_' için önceki karakter harf/rakam olmamalı;
      // ve ileride geçerli bir kapanış olmalı (ayraç bloğunun geri kalanı sayılmaz).
      final canOpen = !nextIsWs &&
          (!intrawordDisabled || last == null || !_isAlnum(last));
      if (canOpen && _findCloser(input, i + len, ch, useLen, intrawordDisabled) >= 0) {
        open(style, marker);
        i += useLen;
        continue;
      }
      write(ch * len);
      i += len;
      continue;
    }

    write(ch);
    i++;
  }

  flush();

  // Kapanmamış biçimler: işareti açıldığı yere geri koy, biçimi kaldır.
  if (openMarkers.isNotEmpty) {
    final pending = openMarkers.entries.toList()
      ..sort((a, b) {
        final r = b.value.runIndex.compareTo(a.value.runIndex);
        if (r != 0) return r;
        final s = b.value.seq.compareTo(a.value.seq);
        return s;
      });
    for (final e in pending) {
      final style = e.key;
      final m = e.value;
      if (m.runIndex >= runs.length) continue;
      final fixed = <MessageRun>[];
      for (var k = 0; k < runs.length; k++) {
        final r = runs[k];
        if (k < m.runIndex) {
          fixed.add(r);
          continue;
        }
        final kept = {...r.styles}..remove(style);
        final newStyles = Set.unmodifiable(kept);
        if (k == m.runIndex) {
          final head = r.text.substring(0, m.charOffset);
          final tail = r.text.substring(m.charOffset);
          if (head.isNotEmpty) fixed.add(MessageRun(head, newStyles));
          fixed.add(MessageRun(m.marker, newStyles));
          if (tail.isNotEmpty) fixed.add(MessageRun(tail, newStyles));
        } else {
          fixed.add(MessageRun(r.text, newStyles));
        }
      }
      runs
        ..clear()
        ..addAll(fixed);
    }
  }

  return _mergeAdjacent(runs);
}

/// Art arda gelen ve aynı biçimleri taşıyan parçaları birleştirir (daha az span).
List<MessageRun> _mergeAdjacent(List<MessageRun> runs) {
  final out = <MessageRun>[];
  for (final r in runs) {
    if (out.isNotEmpty && out.last.styles.length == r.styles.length && out.last.styles.containsAll(r.styles)) {
      final prev = out.removeLast();
      out.add(MessageRun(prev.text + r.text, prev.styles));
    } else {
      out.add(r);
    }
  }
  return out;
}

/// Biçimlendirme işaretlerini çıkarıp düz metni verir (sohbet listesi önizlemesi,
/// bildirim metni gibi yerler için). Kapanmamış işaretler metinde kalır.
String stripMessageFormatting(String input) {
  if (input.isEmpty) return input;
  final buf = StringBuffer();
  for (final r in parseMessageFormatting(input)) {
    buf.write(r.text);
  }
  return buf.toString();
}
