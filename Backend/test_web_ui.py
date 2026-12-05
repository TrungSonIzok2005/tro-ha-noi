"""Browser integration checks. Uses a generated test database, never the live schema.

Install requirements-dev.txt and use installed Chrome/Edge (or set TEST_BROWSER_EXECUTABLE).
"""
from contextlib import closing
import importlib.util
import os
from pathlib import Path
import secrets
import threading
import unittest

import pymysql
from werkzeug.serving import make_server, WSGIRequestHandler
from app import create_app
from database import configuration, connect
from demo_data import seed, DEMO_PASSWORD

BROWSER = next((p for p in [os.environ.get('TEST_BROWSER_EXECUTABLE', ''),
    r'C:\Program Files\Google\Chrome\Application\chrome.exe',
    r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'] if p and Path(p).is_file()), None)
HAS_PLAYWRIGHT = importlib.util.find_spec('playwright') is not None


class QuietHandler(WSGIRequestHandler):
    def log_request(self, *args, **kwargs):
        pass


@unittest.skipUnless(HAS_PLAYWRIGHT and BROWSER, 'Optional browser tests: install requirements-dev.txt and Chrome/Edge.')
class WebUiTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from playwright.sync_api import sync_playwright
        cls.database = 'tro_test_' + secrets.token_hex(8)
        cls.previous = os.environ['MYSQL_USER'], os.environ['MYSQL_PASSWORD']
        os.environ['MYSQL_USER'] = os.environ['MYSQL_TEST_USER']
        os.environ['MYSQL_PASSWORD'] = os.environ['MYSQL_TEST_PASSWORD']
        options = configuration(cls.database)
        options.pop('database')
        with closing(pymysql.connect(**options)) as conn:
            with conn.cursor() as cursor:
                cursor.execute(f'CREATE DATABASE `{cls.database}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci')
        try:
            cls.app = create_app(cls.database)
            seed(cls.database)
            cls.server = make_server('127.0.0.1', 0, cls.app, threaded=True, request_handler=QuietHandler)
            cls.url = f'http://127.0.0.1:{cls.server.server_port}'
            cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
            cls.thread.start()
            cls.playwright = sync_playwright().start()
            cls.browser = cls.playwright.chromium.launch(executable_path=BROWSER, headless=True)
            cls.screenshots = Path(__file__).resolve().parent.parent / 'Frontend' / 'build' / 'web-qa'
            cls.screenshots.mkdir(parents=True, exist_ok=True)
        except Exception:
            cls.tearDownClass()
            raise

    @classmethod
    def tearDownClass(cls):
        try:
            if hasattr(cls, 'browser'):
                cls.browser.close()
            if hasattr(cls, 'playwright'):
                cls.playwright.stop()
            if hasattr(cls, 'server'):
                cls.server.shutdown()
                cls.server.server_close()
            with closing(connect(cls.database)) as conn:
                conn.execute(f'DROP DATABASE `{cls.database}`')
        finally:
            os.environ['MYSQL_USER'], os.environ['MYSQL_PASSWORD'] = cls.previous

    def setUp(self):
        self.context = self.browser.new_context(viewport={'width': 1440, 'height': 1000}, accept_downloads=True)
        self.page = self.context.new_page()
        self.errors = []
        self.page.on('pageerror', lambda error: self.errors.append(str(error)))
        self.page.goto(self.url + '/web/')

    def tearDown(self):
        self.page.screenshot(path=str(self.screenshots / f'{self._testMethodName}-last.png'), full_page=True)
        self.context.close()
        self.assertEqual(self.errors, [], 'Browser JavaScript errors')

    def login(self, role='landlord', email=None, page=None):
        page = page or self.page
        if role == 'admin':
            page.get_by_role('button', name='Quản trị viên', exact=True).click()
        page.get_by_label('Email', exact=True).fill(email or ('admin@demo.trohanoi.test' if role == 'admin' else 'chutro1@demo.trohanoi.test'))
        page.get_by_label('Mật khẩu', exact=True).fill(DEMO_PASSWORD)
        page.get_by_role('button', name='Đăng nhập', exact=True).click()
        page.get_by_role('heading', name='Tổng quan', exact=True).wait_for()

    def navigate(self, label, page=None):
        target = page or self.page
        target.get_by_role('link', name=label, exact=True).click()
        target.get_by_role('heading', name=label, exact=True).wait_for()
        target.locator('.refresh-bar').wait_for(state='hidden')

    def test_01_login_roles_and_direct_route_guard(self):
        from playwright.sync_api import expect
        p = self.page
        p.screenshot(path=str(self.screenshots / 'login-desktop.png'), full_page=True)
        p.get_by_label('Email', exact=True).fill('sinhvien@demo.trohanoi.test')
        p.get_by_label('Mật khẩu', exact=True).fill(DEMO_PASSWORD)
        p.get_by_role('button', name='Đăng nhập', exact=True).click()
        expect(p.locator('#login-error')).to_contain_text('chỉ dành cho quản trị viên và chủ trọ')
        p.get_by_label('Email', exact=True).fill('admin@demo.trohanoi.test')
        p.get_by_role('button', name='Đăng nhập', exact=True).click()
        expect(p.locator('#login-error')).to_contain_text('chọn đúng khu vực')
        self.login('admin')
        p.screenshot(path=str(self.screenshots / 'admin-overview.png'), full_page=True)
        expect(p.get_by_role('button', name='Thêm phòng trọ', exact=True)).to_have_count(0)
        self.navigate('Quản lý tài khoản')
        expect(p.locator('tbody tr')).to_have_count(5)
        p.goto(self.url + '/web/admin/#owner-only')
        expect(p.get_by_role('heading', name='Không có quyền truy cập')).to_be_visible()
        p.get_by_role('button', name='Về tổng quan', exact=True).click()
        p.get_by_role('button', name='Đăng xuất', exact=True).click()
        expect(p.get_by_role('heading', name='Đăng nhập quản lý')).to_be_visible()
        p.get_by_role('button', name='Quản lý trọ', exact=True).click()
        self.login()
        p.goto(self.url + '/web/admin/')
        expect(p.get_by_role('heading', name='Bạn đang ở khu vực khác')).to_be_visible()
        p.get_by_role('button', name='Vào không gian của tôi').click()
        expect(p).to_have_url(self.url + '/web/landlord/#overview')

    def test_02_owner_create_admin_approve_edit_availability_delete(self):
        from playwright.sync_api import expect
        p = self.page
        self.login()
        p.screenshot(path=str(self.screenshots / 'landlord-overview.png'), full_page=True)
        p.get_by_role('button', name='Thêm phòng trọ', exact=True).click()
        form = p.locator('#room-form')
        form.get_by_label('Tên phòng / tiêu đề tin').fill('QA Phòng riêng có ban công')
        form.get_by_label('Khu vực', exact=True).select_option(label='Cầu Giấy')
        form.get_by_label('Số điện thoại liên hệ').fill('0912345678')
        form.get_by_label('Địa chỉ', exact=True).fill('Địa chỉ kiểm thử, Cầu Giấy, Hà Nội')
        form.get_by_label('Giá thuê / tháng (VNĐ)').fill('3500000')
        form.get_by_label('Diện tích (m²)').fill('28')
        form.get_by_label('Mô tả phòng').fill('Phòng kiểm thử độc lập, không sử dụng dữ liệu vận hành.')
        form.get_by_label('Ban công', exact=True).check()
        form.get_by_role('button', name='Đăng phòng chờ duyệt').click()
        expect(p.locator('#modal')).not_to_be_visible()
        self.navigate('Phòng trọ của tôi')
        p.get_by_role('searchbox').fill('QA Phòng riêng')
        expect(p.locator('tbody tr')).to_have_count(1)
        expect(p.locator('tbody')).to_contain_text('Chờ duyệt')
        # Another owner cannot see this newly created private room.
        other_context = self.browser.new_context()
        other = other_context.new_page()
        other.goto(self.url + '/web/')
        self.login(email='chutro2@demo.trohanoi.test', page=other)
        self.navigate('Phòng trọ của tôi', other)
        other.get_by_role('searchbox').fill('QA Phòng riêng')
        expect(other.locator('tbody tr')).to_have_count(0)
        other_context.close()
        # Admin approves through the web, then landlord sees the same record.
        admin_context = self.browser.new_context(viewport={'width': 1440, 'height': 1000})
        a = admin_context.new_page()
        a.goto(self.url + '/web/admin/')
        self.login('admin', page=a)
        self.navigate('Kiểm duyệt tin đăng', a)
        a.get_by_role('searchbox').fill('QA Phòng riêng')
        expect(a.locator('tbody tr')).to_have_count(1)
        a.get_by_role('button', name='Duyệt', exact=True).click()
        a.get_by_role('button', name='Xác nhận duyệt', exact=True).click()
        expect(a.locator('tbody')).to_contain_text('Đã duyệt')
        a.screenshot(path=str(self.screenshots / 'admin-rooms.png'), full_page=True)
        admin_context.close()
        p.get_by_role('button', name='Làm mới', exact=True).click()
        expect(p.locator('tbody')).to_contain_text('Đã duyệt')
        p.get_by_role('button', name='Đã cho thuê', exact=True).click()
        p.get_by_role('button', name='Cập nhật tình trạng', exact=True).click()
        expect(p.locator('tbody')).to_contain_text('Đã cho thuê')
        expect(p.locator('tbody')).to_contain_text('Đã duyệt')
        p.get_by_role('button', name='Sửa', exact=True).click()
        p.locator('#room-form').get_by_label('Giá thuê / tháng (VNĐ)').fill('3600000')
        p.get_by_role('button', name='Lưu & gửi duyệt lại').click()
        expect(p.locator('tbody')).to_contain_text('Chờ duyệt')
        expect(p.locator('tbody')).to_contain_text('3.600.000')
        p.get_by_role('button', name='Chi tiết', exact=True).click()
        p.get_by_role('button', name='Xóa tin', exact=True).click()
        p.get_by_role('button', name='Xóa tin đăng', exact=True).click()
        expect(p.locator('tbody tr')).to_have_count(0)

    def test_03_admin_moderation_search_export(self):
        from playwright.sync_api import expect
        p = self.page
        self.login('admin')
        self.navigate('Quản lý tài khoản')
        p.get_by_role('searchbox').fill('sinhvien@demo')
        expect(p.locator('tbody tr')).to_have_count(1)
        p.get_by_role('button', name='Khóa tài khoản', exact=True).click()
        p.locator('#modal').get_by_role('button', name='Khóa tài khoản', exact=True).click()
        expect(p.locator('tbody')).to_contain_text('Đã khóa')
        p.get_by_role('button', name='Mở khóa', exact=True).click()
        p.locator('#modal').get_by_role('button', name='Mở khóa', exact=True).click()
        expect(p.locator('tbody')).to_contain_text('Hoạt động')
        self.navigate('Kiểm duyệt đánh giá')
        p.get_by_label('Tất cả trạng thái').select_option('visible')
        first = p.locator('tbody tr').first
        comment = first.locator('td').nth(1).inner_text().split('\n')[0]
        first.get_by_role('button', name='Ẩn đánh giá', exact=True).click()
        p.locator('#modal').get_by_role('button', name='Xác nhận', exact=True).click()
        p.get_by_label('Tất cả trạng thái').select_option('review-hidden')
        p.get_by_role('searchbox').fill(comment)
        expect(p.locator('tbody tr')).to_have_count(1)
        p.locator('tbody tr').first.get_by_role('button', name='Hiện đánh giá', exact=True).click()
        p.locator('#modal').get_by_role('button', name='Xác nhận', exact=True).click()
        self.navigate('Xử lý báo cáo')
        p.get_by_label('Tất cả trạng thái').select_option('open')
        p.locator('tbody tr').first.get_by_role('button', name='Xử lý báo cáo', exact=True).click()
        p.get_by_label('Kết quả xử lý').fill('QA đã kiểm tra báo cáo trong database thử nghiệm.')
        p.get_by_role('button', name='Lưu & đóng báo cáo').click()
        expect(p.locator('tbody tr')).to_have_count(0)
        self.navigate('Kiểm duyệt tin đăng')
        p.get_by_role('searchbox').fill('cau giay')
        expect(p.locator('tbody tr')).to_have_count(1)
        with p.expect_download() as download:
            p.get_by_role('button', name='Xuất CSV', exact=True).click()
        self.assertIn('rooms', download.value.suggested_filename)
        self.navigate('Theo dõi lịch hẹn')
        expect(p.locator('tbody tr')).to_have_count(4)
        expect(p.get_by_role('button', name='Hoàn thành', exact=True)).to_have_count(0)

    def test_04_landlord_bookings_reply_mobile_and_profile(self):
        from playwright.sync_api import expect
        p = self.page
        self.login()
        self.navigate('Lịch hẹn xem phòng')
        pending = p.get_by_role('button', name='Xác nhận', exact=True)
        if pending.count():
            pending.first.click()
            p.locator('#modal').get_by_role('button', name='Xác nhận', exact=True).click()
            expect(p.get_by_role('button', name='Hoàn thành', exact=True).first).to_be_visible()
        self.navigate('Đánh giá & phản hồi')
        p.locator('tbody tr').first.get_by_role('button', name='Phản hồi', exact=True).click() if p.locator('tbody tr').first.get_by_role('button', name='Phản hồi', exact=True).count() else p.locator('tbody tr').first.get_by_role('button', name='Sửa phản hồi', exact=True).click()
        p.get_by_label('Phản hồi của bạn').fill('QA cảm ơn bạn đã chia sẻ trải nghiệm về phòng.')
        p.get_by_role('button', name='Gửi phản hồi', exact=True).click()
        expect(p.locator('tbody')).to_contain_text('QA cảm ơn bạn')
        self.navigate('Tài khoản của tôi')
        p.get_by_label('Họ và tên').fill('Chủ trọ kiểm thử web')
        p.get_by_label('Số điện thoại', exact=True).fill('0912345678')
        p.get_by_role('button', name='Lưu thông tin').click()
        expect(p.locator('.sidebar-user')).to_contain_text('Chủ trọ kiểm thử web')
        p.reload()
        expect(p.get_by_label('Họ và tên')).to_have_value('Chủ trọ kiểm thử web')
        p.set_viewport_size({'width': 390, 'height': 844})
        p.get_by_role('button', name='Mở menu', exact=True).click()
        self.navigate('Phòng trọ của tôi')
        expect(p.get_by_role('heading', name='Phòng trọ của tôi')).to_be_visible()
        p.screenshot(path=str(self.screenshots / 'landlord-mobile.png'), full_page=True)
        self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), 390)
        p.get_by_role('button', name='Thêm phòng trọ', exact=True).click()
        expect(p.locator('#room-form')).to_be_visible()
        p.screenshot(path=str(self.screenshots / 'room-editor-mobile.png'), full_page=True)
        p.get_by_role('button', name='Đóng hộp thoại', exact=True).click()

    def test_05_password_revokes_app_and_web_sessions(self):
        from playwright.sync_api import expect
        p = self.page
        self.login(email='chutro2@demo.trohanoi.test')
        old_token = p.evaluate("sessionStorage.getItem('tro-hanoi:web-token')")
        other_session = self.context.request.post(self.url + '/auth/login', data={'email': 'chutro2@demo.trohanoi.test', 'password': DEMO_PASSWORD}).json()['token']
        self.navigate('Tài khoản của tôi')
        p.get_by_label('Mật khẩu hiện tại', exact=True).fill(DEMO_PASSWORD)
        p.get_by_label('Mật khẩu mới', exact=True).fill('Web-test-password-2026!')
        p.get_by_label('Nhập lại mật khẩu mới', exact=True).fill('Web-test-password-2026!')
        p.get_by_role('button', name='Đổi mật khẩu', exact=True).click()
        expect(p.get_by_role('heading', name='Đăng nhập quản lý', exact=True)).to_be_visible()
        for token in (old_token, other_session):
            result = self.context.request.get(self.url + '/me', headers={'Authorization': f'Bearer {token}'})
            self.assertEqual(result.status, 401)
        self.assertIsNone(p.evaluate("sessionStorage.getItem('tro-hanoi:web-token')"))
        p.get_by_label('Email', exact=True).fill('chutro2@demo.trohanoi.test')
        p.get_by_label('Mật khẩu', exact=True).fill('Web-test-password-2026!')
        p.get_by_role('button', name='Đăng nhập', exact=True).click()
        expect(p.get_by_role('heading', name='Tổng quan', exact=True)).to_be_visible()

    def test_06_network_recovery_and_untrusted_content(self):
        from playwright.sync_api import expect
        p = self.page
        self.login()
        token = p.evaluate("sessionStorage.getItem('tro-hanoi:web-token')")
        payload = {'title': '<img src=x onerror=alert(1)>', 'district': 'Cầu Giấy',
            'address': 'Địa chỉ kiểm thử nội dung không tin cậy', 'price': 3200000, 'area': 25,
            'description': '<script>alert("test")</script> Chỉ là văn bản kiểm thử.',
            'phone': '0912345678', 'features': [], 'available': True}
        result = self.context.request.post(self.url + '/rooms', data=payload, headers={'Authorization': f'Bearer {token}'})
        self.assertEqual(result.status, 201)
        p.get_by_role('button', name='Làm mới', exact=True).click()
        self.navigate('Phòng trọ của tôi')
        p.get_by_role('searchbox').fill('<img')
        expect(p.locator('tbody tr')).to_have_count(1)
        self.assertEqual(p.locator('img[src=x]').count(), 0)
        p.get_by_role('button', name='Chi tiết', exact=True).click()
        expect(p.locator('.detail-description')).to_have_text(payload['description'])
        self.assertEqual(p.locator('#modal script').count(), 0)
        p.get_by_role('button', name='Đóng', exact=True).click()
        csv_output = p.evaluate("async () => (await import('/web/assets/core.mjs')).csv([['=1+1', '+CMD', '@SUM(1)', 'Safe']])")
        self.assertIn("\"'=1+1\"", csv_output)
        self.assertIn("\"'+CMD\"", csv_output)
        self.assertIn("\"'@SUM(1)\"", csv_output)
        p.route('**/rooms?scope=mine', lambda route: route.abort())
        p.get_by_role('button', name='Làm mới', exact=True).click()
        expect(p.get_by_role('heading', name='Phòng trọ của tôi', exact=True)).to_be_visible()
        expect(p.locator('#content .error-box')).to_contain_text('Không kết nối được máy chủ')
        expect(p.locator('#content .error-box')).to_contain_text('giữ dữ liệu lần tải trước')
        p.unroute('**/rooms?scope=mine')
        p.get_by_role('button', name='Làm mới', exact=True).click()
        expect(p.get_by_role('heading', name='Phòng trọ của tôi', exact=True)).to_be_visible()
        # Expire only this test token; the web must return to login on the next request.
        self.context.request.post(self.url + '/auth/logout', headers={'Authorization': f'Bearer {token}'})
        p.get_by_role('button', name='Làm mới', exact=True).click()
        expect(p.get_by_role('heading', name='Đăng nhập quản lý', exact=True)).to_be_visible()
        self.assertIsNone(p.evaluate("sessionStorage.getItem('tro-hanoi:web-token')"))

    def test_07_rental_occupants_dates_invoice_and_payment(self):
        from playwright.sync_api import expect
        from datetime import timedelta
        from rentals import today
        p = self.page
        self.login()
        token = p.evaluate("sessionStorage.getItem('tro-hanoi:web-token')")
        headers = {'Authorization': f'Bearer {token}'}
        result = self.context.request.post(self.url + '/rooms', headers=headers, data={
            'title': 'QA Quản lý thuê và thu tiền', 'district': 'Cầu Giấy', 'address': 'Địa chỉ kiểm thử quản lý thuê',
            'price': 3000000, 'area': 30, 'description': 'Phòng dành cho kiểm thử thuê và thu tiền trong database riêng.',
            'phone': '0912345678', 'features': [], 'available': True})
        self.assertEqual(result.status, 201)
        room_id = result.json()['id']
        p.get_by_role('button', name='Làm mới', exact=True).click()
        self.navigate('Người ở & thời hạn thuê')
        p.get_by_role('button', name='Tạo lượt thuê', exact=True).first.click()
        form = p.locator('#rental-lease-form')
        form.get_by_label('Phòng trọ', exact=True).select_option(room_id)
        form.get_by_label('Người thuê đại diện').fill('Người thuê QA')
        form.get_by_label('Điện thoại người thuê').fill('0912345678')
        form.get_by_label('Ngày vào ở', exact=True).fill((today() - timedelta(days=5)).isoformat())
        form.get_by_label('Ngày kết thúc dự kiến').fill((today() + timedelta(days=20)).isoformat())
        form.get_by_label('Tiền thuê mỗi tháng (VNĐ)').fill('3000000')
        form.get_by_label('Tiền đặt cọc (VNĐ)').fill('3000000')
        form.get_by_label('Số người tối đa').fill('2')
        form.get_by_role('button', name='Tạo lượt thuê', exact=True).click()
        expect(p.locator('#modal')).not_to_be_visible()
        p.get_by_role('searchbox').fill('QA Quản lý thuê')
        expect(p.locator('tbody')).to_contain_text('Đã ở 5 ngày')
        expect(p.locator('tbody')).to_contain_text('Sắp hết hạn')
        expect(p.locator('tbody')).to_contain_text('1/2')
        p.get_by_role('button', name='Chi tiết', exact=True).click()
        p.get_by_role('button', name='Thêm người ở', exact=True).click()
        p.get_by_label('Họ và tên người ở').fill('Người ở cùng QA')
        p.locator('#rental-person-form').get_by_role('button', name='Thêm người ở', exact=True).click()
        expect(p.locator('#modal')).not_to_be_visible()
        expect(p.locator('#content tbody tr').first.locator('td').nth(2)).to_contain_text('2/2')
        p.screenshot(path=str(self.screenshots / 'rental-leases-desktop.png'), full_page=True)
        p.get_by_role('button', name='Chi tiết', exact=True).click()
        p.get_by_role('button', name='Thêm người ở', exact=True).click()
        p.get_by_label('Họ và tên người ở').fill('Người vượt sức chứa QA')
        p.locator('#rental-person-form').get_by_role('button', name='Thêm người ở', exact=True).click()
        expect(p.locator('#dialog-error')).to_contain_text('vượt sức chứa')
        p.get_by_role('button', name='Hủy', exact=True).click()
        p.get_by_role('button', name='Lập hóa đơn', exact=True).click()
        invoice = p.locator('#rental-invoice-form')
        invoice.get_by_label('Hạn thanh toán').fill(today().isoformat())
        invoice.get_by_label('Số điện sử dụng (kWh)').fill('50')
        invoice.get_by_label('Giá điện / kWh (VNĐ)').fill('3500')
        invoice.get_by_label('Số nước sử dụng (m³)').fill('4')
        invoice.get_by_label('Giá nước / m³ (VNĐ)').fill('20000')
        invoice.get_by_label('Phí khác (VNĐ)').fill('100000')
        invoice.get_by_label('Giảm trừ (VNĐ)').fill('50000')
        expect(p.locator('#rental-total')).to_have_text('3.305.000 ₫')
        invoice.get_by_role('button', name='Tạo hóa đơn', exact=True).click()
        expect(p.locator('#modal')).not_to_be_visible()
        self.navigate('Hóa đơn & thu tiền')
        p.get_by_role('searchbox').fill('QA Quản lý thuê')
        p.get_by_role('button', name='Thu tiền', exact=True).click()
        p.get_by_label('Số tiền thực nhận (VNĐ)').fill('1000000')
        p.get_by_role('button', name='Xác nhận đã nhận tiền', exact=True).click()
        expect(p.locator('tbody')).to_contain_text('Thu một phần')
        expect(p.locator('tbody')).to_contain_text('2.305.000')
        p.get_by_role('button', name='Thu tiền', exact=True).click()
        p.get_by_label('Hình thức nhận', exact=True).select_option('transfer')
        p.get_by_label('Ghi chú / mã tham chiếu').fill('QA chuyển khoản đã nhận trong kiểm thử')
        p.get_by_role('button', name='Xác nhận đã nhận tiền', exact=True).click()
        expect(p.locator('tbody')).to_contain_text('Đã thu đủ')
        expect(p.get_by_role('button', name='Thu tiền', exact=True)).to_have_count(0)
        p.get_by_role('button', name='Chi tiết', exact=True).click()
        expect(p.locator('#modal')).to_contain_text('Lịch sử thu tiền (2)')
        expect(p.locator('#modal')).to_contain_text('Tiền mặt')
        expect(p.locator('#modal')).to_contain_text('Chuyển khoản')
        expect(p.get_by_role('button', name='Sửa hóa đơn', exact=True)).to_have_count(0)
        p.screenshot(path=str(self.screenshots / 'rental-invoice-payments.png'), full_page=True)
        p.emulate_media(media='print')
        p.screenshot(path=str(self.screenshots / 'rental-invoice-print.png'), full_page=True)
        p.emulate_media(media='screen')
        p.get_by_role('button', name='Đóng', exact=True).click()
        self.navigate('Người ở & thời hạn thuê')
        p.get_by_role('searchbox').fill('QA Quản lý thuê')
        p.get_by_role('button', name='Chi tiết', exact=True).click()
        p.get_by_role('button', name='Gia hạn / cập nhật', exact=True).click()
        p.get_by_label('Ngày kết thúc sau gia hạn').fill((today() + timedelta(days=90)).isoformat())
        p.get_by_role('button', name='Lưu thay đổi', exact=True).click()
        expect(p.locator('tbody')).to_contain_text('Đang ở')
        p.set_viewport_size({'width': 390, 'height': 844})
        expect(p.locator('.sidebar')).not_to_be_visible()
        self.assertEqual(p.evaluate('window.scrollX'), 0)
        p.screenshot(path=str(self.screenshots / 'rental-leases-mobile.png'), full_page=True)
        self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), 390)
        p.set_viewport_size({'width': 1440, 'height': 1000})
        p.get_by_role('button', name='Chi tiết', exact=True).click()
        p.get_by_role('button', name='Trả phòng', exact=True).click()
        p.get_by_role('button', name='Xác nhận trả phòng', exact=True).click()
        expect(p.locator('tbody')).to_contain_text('Đã trả phòng')
        expect(p.locator('tbody')).to_contain_text('0/2')
        self.assertTrue(self.context.request.get(self.url + f'/rooms/{room_id}', headers=headers).json()['available'])
        self.assertEqual(self.context.request.delete(self.url + f'/rooms/{room_id}', headers=headers).status, 409)
        self.navigate('Hóa đơn & thu tiền')
        expect(p.locator('tbody')).to_contain_text('Đã thu đủ')

    def test_08_navigation_reuses_fresh_resources(self):
        from urllib.parse import urlparse
        from playwright.sync_api import expect
        p = self.page
        requests = []
        p.on('request', lambda request: requests.append(urlparse(request.url).path) if request.method == 'GET' else None)
        self.login('admin')
        self.assertEqual(requests.count('/rooms'), 1)
        self.assertEqual(requests.count('/admin/users'), 0)
        self.assertEqual(requests.count('/reviews'), 0)
        self.navigate('Quản lý tài khoản')
        self.assertEqual(requests.count('/admin/users'), 1)
        self.navigate('Tổng quan')
        self.navigate('Quản lý tài khoản')
        self.assertEqual(requests.count('/rooms'), 1)
        self.assertEqual(requests.count('/admin/users'), 1)
        p.get_by_role('button', name='Làm mới', exact=True).click()
        expect(p.locator('.refresh-bar')).not_to_be_visible()
        self.assertEqual(requests.count('/admin/users'), 2)

    def test_09_link_account_exposes_only_its_invoices(self):
        from datetime import timedelta
        from rentals import today
        from playwright.sync_api import expect
        p = self.page
        self.login()
        token = p.evaluate("sessionStorage.getItem('tro-hanoi:web-token')")
        headers = {'Authorization': f'Bearer {token}'}
        room = self.context.request.post(self.url + '/rooms', headers=headers, data={
            'title': 'QA Liên kết hóa đơn trên app', 'district': 'Cầu Giấy', 'address': 'Địa chỉ kiểm thử liên kết',
            'price': 3000000, 'area': 25, 'description': 'Phòng kiểm thử liên kết tài khoản người thuê và hóa đơn.',
            'phone': '0912345678', 'features': [], 'available': True}).json()
        lease = self.context.request.post(self.url + '/landlord/leases', headers=headers, data={
            'room_id': room['id'], 'tenant_name': 'Sinh viên kiểm thử', 'tenant_phone': '0912345678',
            'start_date': today().isoformat(), 'end_date': (today() + timedelta(days=90)).isoformat(),
            'monthly_rent': 3000000, 'deposit': 3000000, 'max_occupants': 2}).json()
        invoice = self.context.request.post(self.url + '/landlord/invoices', headers=headers, data={
            'lease_id': lease['id'], 'period': today().strftime('%Y-%m'), 'due_date': today().isoformat()}).json()
        p.get_by_role('button', name='Làm mới', exact=True).click()
        p.locator('.refresh-bar').wait_for(state='hidden')
        self.navigate('Người ở & thời hạn thuê')
        p.get_by_role('searchbox').fill('QA Liên kết')
        expect(p.locator('tbody tr')).to_have_count(1)
        p.get_by_role('button', name='Chi tiết', exact=True).click()
        p.get_by_role('button', name='Liên kết tài khoản', exact=True).click()
        p.get_by_label('Email đăng nhập app', exact=True).fill('sinhvien@demo.trohanoi.test')
        p.get_by_role('button', name='Lưu liên kết', exact=True).click()
        expect(p.locator('#modal')).not_to_be_visible()
        student = self.context.request.post(self.url + '/auth/login', data={'email': 'sinhvien@demo.trohanoi.test', 'password': DEMO_PASSWORD}).json()['token']
        result = self.context.request.get(self.url + '/tenant/invoices', headers={'Authorization': f'Bearer {student}'})
        self.assertEqual(result.status, 200)
        self.assertIn(invoice['id'], [i['id'] for i in result.json()])
        self.assertNotIn('payments', result.json()[0])
        p.get_by_role('button', name='Chi tiết', exact=True).click()
        expect(p.locator('#modal')).to_contain_text('sinhvien@demo.trohanoi.test')
        p.screenshot(path=str(self.screenshots / 'rental-tenant-account-link.png'), full_page=True)

    def test_10_qr_upload_transfer_review_updates_invoice(self):
        from datetime import timedelta
        import base64
        from io import BytesIO
        from PIL import Image
        from rentals import today
        from playwright.sync_api import expect
        p = self.page
        self.login()
        token = p.evaluate("sessionStorage.getItem('tro-hanoi:web-token')")
        headers = {'Authorization': f'Bearer {token}'}
        room = self.context.request.post(self.url + '/rooms', headers=headers, data={
            'title': 'QA Thanh toán QR', 'district': 'Cầu Giấy', 'address': 'Địa chỉ kiểm thử QR',
            'price': 3000000, 'area': 25, 'description': 'Phòng kiểm thử thanh toán QR, không chuyển tiền thật.',
            'phone': '0912345678', 'features': [], 'available': True}).json()
        lease = self.context.request.post(self.url + '/landlord/leases', headers=headers, data={
            'room_id': room['id'], 'tenant_name': 'Sinh viên kiểm thử QR', 'tenant_phone': '0912345678',
            'start_date': today().isoformat(), 'end_date': (today() + timedelta(days=90)).isoformat(),
            'monthly_rent': 3000000, 'max_occupants': 2, 'tenant_email': 'sinhvien@demo.trohanoi.test'}).json()
        invoice = self.context.request.post(self.url + '/landlord/invoices', headers=headers, data={
            'lease_id': lease['id'], 'period': today().strftime('%Y-%m'), 'due_date': today().isoformat()}).json()
        self.navigate('Thanh toán QR')
        p.get_by_role('button', name='Thêm QR nhận tiền', exact=True).click()
        p.get_by_label('Ngân hàng', exact=True).fill('PRIVATE TEST BANK')
        p.get_by_label('Số tài khoản', exact=True).fill('0000000000')
        p.get_by_label('Tên chủ tài khoản', exact=True).fill('TEST ONLY - DO NOT TRANSFER')
        # Phone screenshots exceed the former 2048 px limit. Some file pickers
        # omit a useful MIME type; the server still verifies actual image bytes.
        phone_image = BytesIO()
        Image.new('RGB', (1440, 3200), 'white').save(phone_image, format='JPEG')
        p.locator('input[name=qr_image]').set_input_files({'name': 'private-phone-test.JPG', 'mimeType': 'application/octet-stream', 'buffer': phone_image.getvalue()})
        p.get_by_role('button', name='Lưu QR nhận tiền', exact=True).click()
        expect(p.locator('#modal')).not_to_be_visible()
        expect(p.get_by_role('img', name='Mã QR nhận tiền của chủ trọ')).to_be_visible()
        saved_profile = self.context.request.get(self.url + '/landlord/payment-profile', headers=headers).json()
        with Image.open(BytesIO(base64.b64decode(saved_profile['qr_image'].split(',')[1]))) as saved_image:
            self.assertEqual(saved_image.size, (922, 2048))
        student = self.context.request.post(self.url + '/auth/login', data={'email': 'sinhvien@demo.trohanoi.test', 'password': DEMO_PASSWORD}).json()['token']
        tenant_headers = {'Authorization': f'Bearer {student}'}
        base = self.url + f'/tenant/invoices/{invoice["id"]}'
        details = self.context.request.get(base + '/transfer', headers=tenant_headers).json()
        submitted = self.context.request.post(base + '/transfer-requests', headers=tenant_headers, data={
            'amount': invoice['total'], 'paid_on': today().isoformat(), 'reference': 'PRIVATE-TEST-REF',
            'profile_revision': details['profile']['revision'], 'request_key': secrets.token_hex(16)})
        self.assertEqual(submitted.status, 201, submitted.text())
        p.get_by_role('button', name='Làm mới', exact=True).click()
        expect(p.get_by_role('button', name='Đối chiếu', exact=True)).to_be_visible()
        p.get_by_role('button', name='Đối chiếu', exact=True).click()
        expect(p.locator('#modal')).to_contain_text('PRIVATE-TEST-REF')
        p.screenshot(path=str(self.screenshots / 'qr-transfer-review.png'), full_page=True)
        p.get_by_label('Ghi chú đối chiếu', exact=True).fill('Đã kiểm tra trong dữ liệu kiểm thử.')
        p.get_by_role('button', name='Đã nhận tiền', exact=True).click()
        expect(p.locator('#modal')).not_to_be_visible()
        p.get_by_role('button', name='Tất cả', exact=True).click()
        expect(p.locator('tbody')).to_contain_text('Đã nhận tiền')
        result = self.context.request.get(base, headers=tenant_headers).json()
        self.assertEqual(result['remaining'], 0)
        self.assertEqual(result['payment_count'], 1)
        p.screenshot(path=str(self.screenshots / 'qr-payment-settings-and-history.png'), full_page=True)
        p.set_viewport_size({'width': 390, 'height': 844})
        self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), 390)
        p.screenshot(path=str(self.screenshots / 'qr-payment-mobile-web.png'), full_page=True)


    def test_11_building_crud_room_locations_vacancies_and_mobile(self):
        from playwright.sync_api import expect
        from demo_buildings import seed_buildings
        seed_buildings(self.database)
        p = self.page
        self.login()
        self.navigate('Tòa nhà & phòng')
        expect(p.locator('.building-card')).to_have_count(4)
        p.screenshot(path=str(self.screenshots / 'buildings-desktop.png'), full_page=True)
        p.locator('.building-card').first.get_by_role('button', name='Xem phòng trống', exact=True).click()
        expect(p.locator('.building-room')).to_have_count(4)
        expect(p.locator('.building-room.occupied')).to_have_count(0)
        p.get_by_label('Tình trạng phòng').select_option('')
        expect(p.locator('.building-room')).to_have_count(8)
        expect(p.locator('.building-room.occupied')).to_have_count(3)
        expect(p.locator('.building-floor')).to_have_count(4)
        p.screenshot(path=str(self.screenshots / 'building-floor-plan.png'), full_page=True)
        p.set_viewport_size({'width': 390, 'height': 844})
        self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), 390)
        p.screenshot(path=str(self.screenshots / 'building-mobile.png'), full_page=True)
        p.set_viewport_size({'width': 1440, 'height': 1000})
        p.get_by_role('button', name='Tất cả tòa nhà', exact=True).click()
        p.get_by_role('button', name='Thêm tòa nhà', exact=True).click()
        form = p.locator('#building-form')
        form.get_by_label('Tên tòa nhà').fill('QA Tòa nhà kiểm thử')
        form.get_by_label('Số tầng').fill('3')
        form.get_by_label('Địa chỉ tòa nhà').fill('Địa chỉ kiểm thử, Hà Nội')
        form.get_by_role('button', name='Lưu tòa nhà').click()
        expect(p.locator('#modal')).not_to_be_visible()
        p.get_by_label('Tìm tòa nhà').fill('QA Toa nha')
        expect(p.locator('.building-card')).to_have_count(1)
        p.get_by_role('button', name='Xem phòng', exact=True).click()
        p.get_by_role('button', name='Thêm phòng trong tòa').click()
        form = p.locator('#room-form')
        expect(form.get_by_label('Tòa nhà', exact=True)).not_to_have_value('')
        form.get_by_label('Số phòng', exact=True).fill('301')
        form.get_by_label('Tầng', exact=True).fill('3')
        form.get_by_label('Tên phòng / tiêu đề tin').fill('QA Phòng 301 trong tòa nhà')
        form.get_by_label('Số điện thoại liên hệ').fill('0912345678')
        form.get_by_label('Giá thuê / tháng (VNĐ)').fill('3000000')
        form.get_by_label('Diện tích (m²)').fill('25')
        form.get_by_label('Mô tả phòng').fill('Phòng kiểm thử liên kết đúng tòa và tầng.')
        form.get_by_role('button', name='Đăng phòng chờ duyệt').click()
        expect(p.locator('#modal')).not_to_be_visible()
        expect(p.locator('.building-room')).to_have_count(1)
        expect(p.locator('.building-floor h3')).to_contain_text('Tầng 3')
        p.get_by_role('button', name='Vị trí', exact=True).click()
        p.get_by_label('Tòa nhà', exact=True).select_option('')
        p.get_by_role('button', name='Lưu vị trí').click()
        expect(p.locator('#modal')).not_to_be_visible()
        expect(p.locator('.building-room')).to_have_count(0)
        p.get_by_role('button', name='Gắn phòng đã có').click()
        p.get_by_label('Phòng đã có', exact=True).select_option(label='QA Phòng 301 trong tòa nhà')
        p.get_by_label('Số phòng', exact=True).fill('201')
        p.get_by_label('Tầng', exact=True).fill('2')
        p.get_by_role('button', name='Lưu vị trí').click()
        expect(p.locator('#modal')).not_to_be_visible()
        expect(p.locator('.building-floor h3')).to_contain_text('Tầng 2')
        p.get_by_role('button', name='Vị trí', exact=True).click()
        p.get_by_label('Tòa nhà', exact=True).select_option('')
        p.get_by_role('button', name='Lưu vị trí').click()
        expect(p.locator('#modal')).not_to_be_visible()
        p.get_by_role('button', name='Xóa tòa', exact=True).click()
        p.get_by_role('button', name='Xóa tòa nhà', exact=True).click()
        expect(p.locator('#modal')).not_to_be_visible()
        expect(p.locator('.building-card')).to_have_count(0)
        # Building management stays outside the admin portal.
        p.get_by_role('button', name='Đăng xuất', exact=True).click()
        self.login('admin')
        expect(p.get_by_role('link', name='Tòa nhà & phòng', exact=True)).to_have_count(0)
        p.goto(self.url + '/web/admin/#buildings')
        expect(p.get_by_role('heading', name='Không có quyền truy cập')).to_be_visible()


    def test_13_search_keeps_input_and_composition_and_small_layout(self):
        from playwright.sync_api import expect
        self.login()
        p = self.page
        self.navigate('Phòng trọ của tôi')
        search = p.get_by_role('searchbox')
        original = search.element_handle()
        original.evaluate("""el => {
            el.focus();
            el.dispatchEvent(new CompositionEvent('compositionstart', {bubbles:true}));
            el.value = 'Cầ';
            el.dispatchEvent(new InputEvent('input', {bubbles:true, isComposing:true}));
        }""")
        p.wait_for_timeout(220)
        self.assertTrue(original.evaluate('(el) => el.isConnected'))
        original.evaluate("""el => {
            el.value = 'Cầu Giấy';
            el.dispatchEvent(new CompositionEvent('compositionend', {bubbles:true}));
        }""")
        expect(p.locator('tbody')).to_contain_text('Cầu Giấy')
        self.assertTrue(original.evaluate('(el) => el.isConnected && document.activeElement === el'))
        search.fill('không có kết quả kiểm thử')
        expect(p.get_by_text('Chưa có phòng phù hợp', exact=True)).to_be_visible()
        search.fill('')
        expect(p.locator('tbody tr')).not_to_have_count(0)
        self.assertTrue(original.evaluate('(el) => el.isConnected'))
        p.set_viewport_size({'width': 1366, 'height': 650})
        p.get_by_role('link', name='Tài khoản của tôi', exact=True).scroll_into_view_if_needed()
        expect(p.get_by_role('link', name='Tài khoản của tôi', exact=True)).to_be_in_viewport()
        p.screenshot(path=str(self.screenshots / 'refined-rooms-laptop.png'), full_page=True)
        p.emulate_media(reduced_motion='reduce')
        p.set_viewport_size({'width': 320, 'height': 720})
        self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), 321)
        p.screenshot(path=str(self.screenshots / 'refined-rooms-320.png'), full_page=True)
        p.set_viewport_size({'width': 1440, 'height': 900})
        # This test must also work alone, before the building CRUD test runs.
        token = p.evaluate("sessionStorage.getItem('tro-hanoi:web-token')")
        created = p.request.post(self.url + '/landlord/buildings',
            headers={'Authorization': 'Bearer ' + token}, data={
                'name': 'QA Tòa nhà tìm kiếm', 'address': 'Địa chỉ kiểm thử tại Cầu Giấy, Hà Nội',
                'district': 'Cầu Giấy', 'floors': 3, 'notes': '',
            })
        self.assertTrue(created.ok)
        self.navigate('Tòa nhà & phòng')
        p.get_by_role('button', name='Làm mới', exact=True).click()
        expect(p.locator('.refresh-bar')).to_have_count(0)
        building_search = p.get_by_role('searchbox')
        original = building_search.element_handle()
        building_search.fill('không có tòa nhà kiểm thử')
        expect(p.get_by_text('Không tìm thấy tòa nhà', exact=True)).to_be_visible()
        building_search.fill('')
        expect(p.locator('.building-card')).not_to_have_count(0)
        self.assertTrue(original.evaluate('(el) => el.isConnected && document.activeElement === el'))
        p.screenshot(path=str(self.screenshots / 'refined-buildings.png'), full_page=True)

    def test_14_large_list_throttled_cpu_keeps_dom_bounded(self):
        from playwright.sync_api import expect
        import json
        self.login()
        p = self.page
        token = p.evaluate("sessionStorage.getItem('tro-hanoi:web-token')")
        source = p.request.get(self.url + '/rooms?scope=mine', headers={'Authorization': 'Bearer ' + token}).json()[0]
        records = [{**source, 'id': 'qa-perf-' + str(n), 'title': f'Phòng hiệu năng {n:04d}'} for n in range(2000)]
        p.route('**/rooms?scope=mine', lambda route: route.fulfill(json=records))
        self.navigate('Phòng trọ của tôi')
        p.get_by_role('button', name='Làm mới', exact=True).click()
        expect(p.locator('.pagination')).to_contain_text('2000')
        expect(p.locator('tbody tr')).to_have_count(8)
        requests = []
        p.on('request', lambda request: requests.append(request.url) if '/rooms?' in request.url else None)
        cdp = self.context.new_cdp_session(p)
        cdp.send('Emulation.setCPUThrottlingRate', {'rate': 6})
        search = p.get_by_role('searchbox')
        original = search.element_handle()
        start = p.evaluate('performance.now()')
        search.fill('hiệu năng 1999')
        expect(p.locator('tbody tr')).to_have_count(1)
        expect(p.locator('tbody')).to_contain_text('1999')
        elapsed = round(p.evaluate('performance.now()') - start)
        self.assertTrue(original.evaluate('(el) => el.isConnected'))
        self.assertLess(p.locator('*').count(), 1500)
        self.assertEqual(requests, [])
        (self.screenshots / 'refined-performance.json').write_text(json.dumps({
            'rooms': 2000, 'cpu_throttle': 6, 'search_to_result_ms': elapsed,
            'dom_nodes': p.locator('*').count(), 'rows_after_filter': p.locator('tbody tr').count(),
            'room_requests_during_typing': len(requests),
            'note': 'Synthetic browser test; not a guarantee for every physical device.'
        }, indent=2), encoding='utf-8')
        cdp.send('Emulation.setCPUThrottlingRate', {'rate': 1})

    def test_12_community_review_notifications_and_appeal(self):
        from playwright.sync_api import expect
        # Public evidence is synthetic and only exists in this generated test DB.
        with self.app.app_context():
            service = self.app.extensions['community']
            owner = service.db().execute("SELECT id FROM users WHERE email='chutro1@demo.trohanoi.test'").fetchone()['id']
            service.enqueue(owner, 'room', 'qa-community-source', 'do ngu <img src=x onerror=alert(1)> QA moderation')
            service.db().commit()
            while service.process_one(): pass
        self.login('admin')
        self.navigate('An toàn cộng đồng')
        p = self.page
        expect(p.get_by_text('Đang dùng quy tắc phát hiện; chưa bật mô hình AI', exact=True)).to_be_visible()
        row = p.locator('tr').filter(has_text='QA moderation')
        row.get_by_role('button', name='Xem bằng chứng').click()
        expect(p.locator('.community-evidence')).to_contain_text('<img src=x onerror=alert(1)>')
        expect(p.locator('.community-evidence img')).to_have_count(0)
        p.screenshot(path=str(self.screenshots / 'community-admin-evidence.png'), full_page=True)
        p.get_by_role('button', name='Xác nhận vi phạm', exact=True).click()
        p.get_by_label('Lý do xử lý').fill('Đã đọc ngữ cảnh, xác nhận lời xúc phạm trực tiếp.')
        p.get_by_role('checkbox').check()
        p.get_by_role('button', name='Lưu quyết định').click()
        expect(p.locator('#modal')).not_to_be_visible()
        p.get_by_label('Lọc kiểm duyệt').select_option('confirmed')
        expect(p.locator('tr').filter(has_text='QA moderation')).to_contain_text('1 vi phạm đã xác nhận')
        p.get_by_role('button', name='Đăng xuất', exact=True).click()
        p.goto(self.url + '/web/landlord/')
        self.login()
        self.navigate('Thông báo')
        expect(p.get_by_text('Thông báo vi phạm tiêu chuẩn cộng đồng', exact=True)).to_be_visible()
        expect(p.get_by_role('link', name='An toàn cộng đồng', exact=True)).to_have_count(0)
        p.get_by_role('button', name='Đề nghị xem lại', exact=True).click()
        p.get_by_label('Giải trình').fill('Đề nghị đọc lại ngữ cảnh của dữ liệu kiểm thử.')
        p.get_by_role('button', name='Gửi đề nghị', exact=True).click()
        expect(p.locator('#modal')).not_to_be_visible()
        expect(p.get_by_text('Đề nghị đang chờ xem xét.', exact=True)).to_be_visible()
        p.set_viewport_size({'width': 390, 'height': 844})
        p.screenshot(path=str(self.screenshots / 'community-owner-mobile.png'), full_page=True)
        self.assertLessEqual(p.evaluate('document.documentElement.scrollWidth'), 391)


if __name__ == '__main__':
    unittest.main()
