#!/usr/bin/env python3
"""Draws the synthetic test pages (HTML) and renders them to PNG with headless Chrome.
Run: python3 tool/scan_quality/make_samples.py   (needs google-chrome)"""
import os, subprocess, tempfile

OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'test_assets', 'scan_quality')
os.makedirs(OUT, exist_ok=True)

BODY = """
<h2 style="margin:0 0 14px">Quarterly Report 2026</h2>
<p>The team finished the year with steady growth. Sales rose in every region and the new
product line was accepted well by customers. Costs were kept under control, and the support
desk answered most requests on the same day.</p>
<p>Next year we plan to open two more offices, hire twelve people and release the mobile
version of the main product. Small print here is 9 pixels high to test how sharp text stays.</p>
<table style="border-collapse:collapse;width:100%;margin:14px 0">
<tr><th align=left style="border-bottom:2px solid #222">Item</th><th align=right style="border-bottom:2px solid #222">Qty</th><th align=right style="border-bottom:2px solid #222">Price</th></tr>
<tr><td>Notebook</td><td align=right>2</td><td align=right>45.50</td></tr>
<tr><td>Pen set</td><td align=right>10</td><td align=right>120.00</td></tr>
<tr><td>Folder</td><td align=right>1</td><td align=right>7.25</td></tr>
</table>
<p style="font-size:9px">Terms: payment is due within 30 days. Late payments may carry a fee. This paragraph is small on
purpose so that blur and noise show up clearly in the measurements.</p>
"""

def page(bg, paper, extra_css='', overlay='', body=BODY, w=1200, h=1600, paper_css=''):
    return f"""<html><body style="margin:0;width:{w}px;height:{h}px;background:{bg};overflow:hidden;position:relative;font-family:'Liberation Serif',serif">
<div style="position:absolute;left:90px;top:80px;right:90px;bottom:100px;background:{paper};padding:60px 70px;font-size:26px;line-height:1.5;color:#1a1a1a;{paper_css}">{body}</div>
{overlay}<style>{extra_css}</style></body></html>"""

NOISE = '<svg style="position:absolute;inset:0;width:100%;height:100%;mix-blend-mode:multiply;opacity:.55" xmlns="http://www.w3.org/2000/svg"><filter id="n"><feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2"/><feColorMatrix type="saturate" values="0"/></filter><rect width="100%" height="100%" filter="url(#n)"/></svg>'
SHADOW = '<div style="position:absolute;inset:0;background:linear-gradient(115deg,rgba(0,0,0,.0) 25%,rgba(0,0,0,.55) 100%);mix-blend-mode:multiply"></div>'
FINGER = '<div style="position:absolute;left:0;top:700px;width:140px;height:260px;border-radius:70px;background:#d9a384"></div>'

samples = {
 '01_clean':   page('#7a7a7a', '#fdfdfb'),
 '02_shadow':  page('#7a7a7a', '#fbfaf5', overlay=SHADOW),
 '03_dim':     page('#3a3a3a', '#d8d3bd', extra_css='body{filter:brightness(.62) contrast(.8)}'),
 '04_blur':    page('#7a7a7a', '#fdfdfb', extra_css='body>div{filter:blur(1.8px)}'),
 '05_noise':   page('#7a7a7a', '#f2efe6', overlay=NOISE),
 '06_tilted':  page('#5b4a3a', '#f8f6ee', paper_css='transform:rotate(3deg);box-shadow:0 14px 40px #000a'),
 '07_receipt': page('#8a8a8a', '#ecebe4', body='<div style="font-family:monospace;font-size:24px;color:#555">SHOP 24<br>------------------<br>MILK 2L &nbsp;&nbsp;&nbsp; 3.20<br>BREAD &nbsp;&nbsp;&nbsp;&nbsp;&nbsp; 2.50<br>EGGS 12 &nbsp;&nbsp;&nbsp; 4.10<br>------------------<br>TOTAL &nbsp;&nbsp;&nbsp;&nbsp; 9.80</div>', paper_css='left:300px;right:300px;color:#777'),
 '08_colour':  page('#7a7a7a', '#fffdf4', body=BODY + '<div style="display:inline-block;border:4px solid #c0392b;color:#c0392b;padding:6px 16px;font-weight:900;transform:rotate(-8deg)">PAID</div><span style="background:#ffeb3b;padding:2px 6px;margin-left:30px">highlighted text</span>'),
 '09_finger':  page('#7a7a7a', '#fdfdfb', overlay=FINGER),
}
tmp = tempfile.mkdtemp()
for name, html in samples.items():
    f = os.path.join(tmp, name + '.html')
    open(f, 'w').write(html)
    subprocess.run(['google-chrome', '--headless=new', '--no-sandbox', '--disable-gpu', '--hide-scrollbars',
                    '--window-size=1200,1600', f'--screenshot={os.path.abspath(os.path.join(OUT, name + ".png"))}', 'file://' + f],
                   check=True, capture_output=True)
    print('made', name)
