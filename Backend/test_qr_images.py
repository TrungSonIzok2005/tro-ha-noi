"""Regression checks for bank image exports; fixtures contain no real bank data."""
import base64
from io import BytesIO
import secrets
import unittest

from PIL import Image, ImageDraw

from rental_qr import MAX_QR_BYTES, MAX_QR_UPLOAD_BYTES, normalize_qr_image


def image_uri(image, format='PNG', mime=None, **options):
    output = BytesIO()
    image.save(output, format=format, **options)
    return 'data:' + (mime or Image.MIME[format]) + ';base64,' + base64.b64encode(output.getvalue()).decode('ascii')


class QrImageTests(unittest.TestCase):
    def test_phone_jpeg_is_resized_oriented_and_metadata_removed(self):
        image = Image.new('RGB', (4000, 3000), 'white')
        ImageDraw.Draw(image).rectangle((0, 0, 1000, 1000), fill='black')
        exif = Image.Exif()
        exif[274] = 6  # A phone image requiring a clockwise quarter-turn.
        exif[270] = 'Private metadata must not be retained'
        raw = normalize_qr_image(image_uri(image, 'JPEG', 'image/jpg', exif=exif))
        with Image.open(BytesIO(raw)) as result:
            self.assertEqual(result.format, 'PNG')
            self.assertEqual(result.size, (1536, 2048))
            self.assertEqual(result.mode, 'RGB')
            self.assertEqual(dict(result.getexif()), {})
            self.assertNotIn('exif', result.info)
            self.assertLess(max(result.getpixel((result.width - 20, 20))), 30)
            self.assertGreater(min(result.getpixel((20, 20))), 230)
        self.assertLessEqual(len(raw), MAX_QR_BYTES)

    def test_png_over_old_two_megabyte_limit_is_optimized(self):
        image = Image.frombytes('RGB', (1100, 1100), secrets.token_bytes(1100 * 1100 * 3))
        uri = image_uri(image)
        self.assertGreater(len(base64.b64decode(uri.split(',')[1])), 2 * 1024 * 1024)
        raw = normalize_qr_image(uri)
        self.assertLessEqual(len(raw), MAX_QR_BYTES)
        with Image.open(BytesIO(raw)) as result:
            self.assertEqual(result.size, (768, 768))

    def test_transparent_webp_has_white_background(self):
        raw = normalize_qr_image(image_uri(Image.new('RGBA', (300, 300), (0, 0, 0, 0)), 'WEBP', lossless=True))
        with Image.open(BytesIO(raw)) as result:
            self.assertEqual(result.getpixel((10, 10)), (255, 255, 255))

    def test_bad_files_and_decode_limits_have_specific_errors(self):
        for value in ('data:image/svg+xml;base64,PHN2Zy8+', 'data:image/heic;base64,AAAA', 'https://example.test/qr.jpg'):
            with self.subTest(value=value), self.assertRaises(ValueError):
                normalize_qr_image(value)
        with self.assertRaisesRegex(ValueError, '100 px'):
            normalize_qr_image(image_uri(Image.new('RGB', (80, 200))))
        with self.assertRaisesRegex(ValueError, '16 triệu'):
            normalize_qr_image(image_uri(Image.new('RGB', (4500, 4000)), 'JPEG'))
        with self.assertRaisesRegex(ValueError, '10 MB'):
            normalize_qr_image('data:image/png;base64,' + 'A' * (4 * ((MAX_QR_UPLOAD_BYTES + 2) // 3) + 4))
        with self.assertRaisesRegex(ValueError, 'nội dung ảnh'):
            normalize_qr_image('data:image/jpeg;base64,' + base64.b64encode(b'not a JPEG file').decode())
        with self.assertRaisesRegex(ValueError, 'bị lỗi'):
            normalize_qr_image('data:image/png;base64,@@@')
