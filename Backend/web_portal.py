"""Serve the management portal alongside the API, without a separate web server."""
from pathlib import Path
from flask import redirect, send_from_directory, request

WEB_ROOT = Path(__file__).resolve().parent.parent / 'Frontend' / 'Web'


def register_web(app):
    @app.get('/')
    def web_redirect():
        return redirect('/web/')

    @app.get('/web')
    def web_slash():
        return redirect('/web/')

    @app.get('/web/')
    @app.get('/web/admin/')
    @app.get('/web/landlord/')
    def web_index():
        return send_from_directory(WEB_ROOT, 'index.html')

    @app.get('/web/assets/<path:filename>')
    def web_asset(filename):
        return send_from_directory(WEB_ROOT / 'assets', filename)

    @app.after_request
    def web_headers(response):
        if request.path.startswith('/web'):
            response.headers['Content-Security-Policy'] = (
                "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; "
                "img-src 'self' data:; connect-src 'self'; object-src 'none'; "
                "base-uri 'self'; form-action 'self'; frame-ancestors 'none'"
            )
            response.headers['Referrer-Policy'] = 'same-origin'
            response.headers['X-Frame-Options'] = 'DENY'
        return response
