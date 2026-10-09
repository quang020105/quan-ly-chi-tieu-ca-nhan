"""Verify actual app-generated QA PDFs after report_pdf_test.dart (pypdf/pdfplumber)."""
import argparse
import json
import re
from pathlib import Path
from pypdf import PdfReader
import pdfplumber

parser = argparse.ArgumentParser()
parser.add_argument('--folder', default='.dart_tool/tmp/pdfs')
args = parser.parse_args()
folder = Path(args.folder)
results = {}
for name in ['empty', 'many', 'long']:
    path = folder / f'{name}.pdf'
    reader = PdfReader(path)
    texts = [page.extract_text() or '' for page in reader.pages]
    text = '\n'.join(texts)
    assert 'BÁO CÁO THU CHI CÁ NHÂN' in text, (name, 'Vietnamese title')
    assert 'Khoảng thời gian:' in text
    for label in ['Tổng thu', 'Tổng chi', 'Chênh lệch']:
        assert label in text, (name, label)
    assert '\ufffd' not in text, (name, 'replacement glyph')
    if name == 'empty':
        assert len(reader.pages) == 1
        assert 'Không phát sinh giao dịch trong kỳ' in text
    if name == 'many':
        assert len(reader.pages) > 20
        markers = re.findall(r'REC\d{5}', text)
        assert len(markers) == 2000, len(markers)
        assert set(markers) == {f'REC{i:05d}' for i in range(2000)}
        assert len(set(markers)) == len(markers), 'Duplicate or missing transaction'
        for page in texts:
            assert 'Danh mục' in page and 'Ghi chú' in page, 'Missing repeated table header'
    if name == 'long':
        assert len(reader.pages) > 1
        assert text.count('LONG_RECORD') == 1
        assert 'Thanh toán tiền điện' in text
    # Text-only bounds check supplements PNG inspection; no text may leave a page.
    with pdfplumber.open(path) as pdf:
        for index, page in enumerate(pdf.pages):
            for char in page.chars:
                assert char['x0'] >= -1 and char['x1'] <= page.width + 1, (name, index, char)
                assert char['top'] >= -1 and char['bottom'] <= page.height + 1, (name, index, char)
    results[name] = {'pages': len(reader.pages), 'bytes': path.stat().st_size}
print(json.dumps(results, ensure_ascii=False))
