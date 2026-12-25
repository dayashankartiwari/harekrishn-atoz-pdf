// Icon set from the agreed design canvas (24 grid, 2 stroke, round ends). Generated from the canvas SVGs.
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

const Map<String, String> _paths = {
  'plus': '<path d="M12 5v14M5 12h14"/>',
  'scan': '<path d="M3 9V7a4 4 0 0 1 4-4h2M15 3h2a4 4 0 0 1 4 4v2M21 15v2a4 4 0 0 1-4 4h-2M9 21H7a4 4 0 0 1-4-4v-2M7 12h10"/>',
  'gallery': '<path d="M7 4h10a4 4 0 0 1 4 4v8a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4V8a4 4 0 0 1 4-4zM4 17l4.5-4a2 2 0 0 1 2.7 0L15 16.5M16 9h.01"/>',
  'files': '<path d="M3 8a3 3 0 0 1 3-3h3.2a2 2 0 0 1 1.6.8l.8 1.2H18a3 3 0 0 1 3 3v7a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3z"/>',
  'imp': '<path d="M12 4v10M8 10.5l4 4 4-4M5 16v1a3 3 0 0 0 3 3h8a3 3 0 0 0 3-3v-1"/>',
  'photos': '<rect x="3" y="3" width="11" height="11" rx="3"/><path d="M3 11.5l3-3a1.5 1.5 0 0 1 2 0l3 3M15 17.5h6M18.5 15l2.5 2.5-2.5 2.5"/>',
  'merge': '<rect x="3" y="3" width="7" height="7" rx="2"/><rect x="14" y="3" width="7" height="7" rx="2"/><path d="M6.5 13v1.5a2 2 0 0 0 2 2H12M17.5 13v1.5a2 2 0 0 1-2 2H12M12 16.5V21"/>',
  'split': '<rect x="8" y="3" width="8" height="7" rx="2"/><path d="M12 10v2.5a2 2 0 0 1-2 2H8.5A1.5 1.5 0 0 0 7 16v5M12 12.5a2 2 0 0 0 2 2h1.5A1.5 1.5 0 0 1 17 16v5"/>',
  'reorder': '<path d="M4 7h9M4 12h9M4 17h9M19 5v14M16.5 7.5L19 5l2.5 2.5M16.5 16.5L19 19l2.5-2.5"/>',
  'compress': '<path d="M7 3h10a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM9.5 8l2.5 2.5L14.5 8M9.5 16l2.5-2.5 2.5 2.5"/>',
  'etext': '<path d="M3 8V7a4 4 0 0 1 4-4h1M16 3h1a4 4 0 0 1 4 4v1M21 16v1a4 4 0 0 1-4 4h-1M8 21H7a4 4 0 0 1-4-4v-1M8.5 9h7M12 9v7"/>',
  'edit': '<path d="M5 7V5.5h13V7M11.5 5.5V16M9 16h5M17 20l4-4-1.5-1.5-4 4V20z"/>',
  'sign': '<path d="M14.5 4.5l5 5L9 20H4v-5zM12.5 6.5l5 5M12 21.5h9"/>',
  'wm': '<path d="M12 3.5c-3 3.6-5 6.3-5 9a5 5 0 0 0 10 0c0-2.7-2-5.4-5-9zM9.6 14a2.6 2.6 0 0 0 2.2 2.4"/>',
  'nowm': '<path d="M12 3.5c-3 3.6-5 6.3-5 9a5 5 0 0 0 10 0c0-2.7-2-5.4-5-9zM4 4l16 16"/>',
  'lock': '<path d="M7.5 11V8a4.5 4.5 0 0 1 9 0v3M6 11h12a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2zM12 14.5v2.5"/>',
  'unlock': '<path d="M7.5 11V8a4.5 4.5 0 0 1 8.6-1.8M6 11h12a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2zM12 14.5v2.5"/>',
  'print': '<path d="M7 9V5a1 1 0 0 1 1-1h8a1 1 0 0 1 1 1v4"/><rect x="3.5" y="9" width="17" height="8" rx="3"/><path d="M7 14h10v5a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1z"/>',
  'p2img': '<rect x="3" y="3" width="11" height="14" rx="3"/><path d="M3 12l3-3a1.5 1.5 0 0 1 2 0l3 3M15 17.5h6M17.5 15L15 17.5l2.5 2.5"/>',
  'i2doc': '<path d="M7 3h7l5 5v11a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM14 3v5h5"/><path d="M9 14h6M9 17.5h4"/>',
  'p2doc': '<path d="M7 3h7l5 5v11a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM14 3v5h5"/><path d="M9 13.5h6M9 17h6"/>',
  'p2xls': '<path d="M7 3h7l5 5v11a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM14 3v5h5"/><path d="M9 12.5h6M9 15h6M9 17.5h6M12 12v6"/>',
  'p2ppt': '<path d="M7 3h7l5 5v11a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM14 3v5h5"/><rect x="8.5" y="12" width="7" height="4.5" rx=".8"/><path d="M12 16.5v2"/>',
  'd2pdf': '<path d="M7 3h7l5 5v11a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM14 3v5h5"/><path d="M9 14v4M9 14h1.3a1.2 1.2 0 0 1 0 2.4H9"/>',
  'd2img': '<path d="M7 3h7l5 5v11a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM14 3v5h5"/><path d="M8 18l2.5-2.5a1 1 0 0 1 1.4 0L14 18"/>',
  'atext': '<path d="M5 6V5h14v1M12 5v14M9 19h6"/>',
  'doodle': '<path d="M3.5 16c2.5-8 4.5 3 7.5-2s5-5 9.5-1"/>',
  'hl': '<path d="M14.5 4.5l5 5-7 7h-5v-5zM6 20.5h9"/>',
  'mask': '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12zM4 4l16 16"/>',
  'unmask': '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/>',
  'idc': '<rect x="3" y="5" width="18" height="14" rx="3.5"/><circle cx="9" cy="11" r="2"/><path d="M6.5 16c.6-1.6 4.4-1.6 5 0M14 10h4M14 14h3"/>',
  'qr': '<path d="M3 9V7a4 4 0 0 1 4-4h2M15 3h2a4 4 0 0 1 4 4v2M21 15v2a4 4 0 0 1-4 4h-2M9 21H7a4 4 0 0 1-4-4v-2"/><rect x="7.5" y="7.5" width="3" height="3" rx=".8"/><rect x="13.5" y="7.5" width="3" height="3" rx=".8"/><rect x="7.5" y="13.5" width="3" height="3" rx=".8"/><path d="M13.5 13.5h3v3"/>',
  'math': '<rect x="4" y="3" width="16" height="18" rx="4"/><path d="M8 8h8M8 13h2M8 17h2M14 12.5v5M11.5 15h5"/>',
  'camera': 'M4 9a3 3 0 0 1 3-3h1.5l1-1.5h5l1 1.5H17a3 3 0 0 1 3 3v7a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3zM12 9.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z',
  'stamp': '<path d="M5 21h14M6 17h12v-2.5a3 3 0 0 0-3-3h-1V8a2 2 0 1 0-4 0v3.5H9a3 3 0 0 0-3 3z"/>',
  'tag': '<path d="M3 12V4.5A1.5 1.5 0 0 1 4.5 3H12l9 9-8 8z"/><circle cx="8" cy="8" r="1.2"/>',
  'move': '<path d="M3 8a3 3 0 0 1 3-3h3.2a2 2 0 0 1 1.6.8l.8 1.2H18a3 3 0 0 1 3 3v7a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3z"/><path d="M9 13h6M12.5 10.5L15 13l-2.5 2.5"/>',
  'delete': 'M5 7h14M9 7V5a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2M7 7l.8 11a2 2 0 0 0 2 1.8h4.4a2 2 0 0 0 2-1.8L17 7M10 11v5M14 11v5',
  'rotate': 'M20 11a8 8 0 1 0-2.3 5.7M20 5v6h-6',
  'crop': 'M7 3v14h14M3 7h14v14',
  'pagenum': 'M9.5 4L8 20M16 4l-1.5 16M5 9h14M4.5 15h14',
  'share': 'M12 15V4M8 8l4-4 4 4M5 13v4a3 3 0 0 0 3 3h8a3 3 0 0 0 3-3v-4',
  'grid': '<rect x="4" y="4" width="6.5" height="6.5" rx="2.4"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="2.4"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="2.4"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="2.4"/>',
  'list': 'M8.5 6h11.5M8.5 12h11.5M8.5 18h11.5M4 6h.01M4 12h.01M4 18h.01',
  'star': 'M12 3.8l2.4 4.9 5.4.8-3.9 3.8.9 5.4-4.8-2.5-4.8 2.5.9-5.4-3.9-3.8 5.4-.8z',
  'tune': '<path d="M4 7h9M17 7h3M4 17h3M11 17h9M4 12h5M13 12h7"/><circle cx="15" cy="7" r="2.2"/><circle cx="9" cy="17" r="2.2"/><circle cx="11" cy="12" r="2.2"/>',
  'globe': '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.8 2.6 4 5.6 4 9s-1.2 6.4-4 9c-2.8-2.6-4-5.6-4-9s1.2-6.4 4-9z"/>',
  'folderplus': '<path d="M3 8a3 3 0 0 1 3-3h3.2a2 2 0 0 1 1.6.8l.8 1.2H18a3 3 0 0 1 3 3v7a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3z"/><path d="M12 10.5v5M9.5 13h5"/>',
  'help': '<circle cx="12" cy="12" r="9"/><path d="M9.5 9.6a2.6 2.6 0 1 1 3.7 2.3c-.8.4-1.2 1-1.2 1.8M12 17h.01"/>',
  'play': '<rect x="3" y="5" width="18" height="14" rx="4"/><path d="M10.5 9.6v4.8l4-2.4z"/>',
  'info': '<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/>',
  'bell': 'M6 16v-5a6 6 0 0 1 12 0v5l1.5 2h-15zM10 20.5a2 2 0 0 0 4 0',
  'filter': '<circle cx="9" cy="12" r="5.5"/><circle cx="15" cy="12" r="5.5"/>',
  'erase': '<path d="M9 19.5h11M5.4 14.4l8.5-8.5a2 2 0 0 1 2.8 0l2.4 2.4a2 2 0 0 1 0 2.8L12.2 19.5H8.6a2 2 0 0 1-1.4-.6l-1.8-1.8a2 2 0 0 1 0-2.7zM9.5 10.5l5 5"/>',
  'sun': '<circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6l1.4 1.4M17 17l1.4 1.4M18.4 5.6L17 7M7 17l-1.4 1.4"/>',
  'swap': 'M4 8h14M14.5 4.5L18 8l-3.5 3.5M20 16H6M9.5 12.5L6 16l3.5 3.5',
  'doc': '<path d="M7 3h7l5 5v11a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM14 3v5h5"/>',
  'pdfpage': '<path d="M7 3h7l5 5v11a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM14 3v5h5"/><path d="M9 13h6M9 16.5h4"/>',
  'check': 'M5 12.5l4.5 4.5L19 7.5',
};

/// Names usable with [SfIcon].
Iterable<String> get sfIconNames => _paths.keys;

/// A canvas icon drawn in [color] (rounded outline, 2 px on a 24 grid).
class SfIcon extends StatelessWidget {
  const SfIcon(this.name, {super.key, this.size = 24, this.color, this.filled = false});

  final String name;
  final double size;
  final Color? color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF1B2A4E);
    final hex = '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    final p = _paths[name] ?? _paths['files']!;
    final fill = filled ? '$hex" fill-opacity="0.18' : 'none';
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
        '<g fill="$fill">${_markup(p)}</g></svg>';
    return SizedBox(width: size, height: size, child: SvgPicture.string(svg));
  }
}

String _markup(String p) => p.startsWith('<') ? p : '<path d="$p"/>';
