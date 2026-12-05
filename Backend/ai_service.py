"""Optional Gemini adapter. Keys stay server-side; no tools, private ledgers or logs."""
import json
import os
import re
import urllib.request


class AiUnavailable(Exception):
    pass


def configured():
    return bool(os.environ.get('GEMINI_API_KEY', '').strip() and re.fullmatch(r'[A-Za-z0-9._-]{1,80}', os.environ.get('AI_MODEL', '')))


def redact(value):
    value = re.sub(r'[^\s@]+@[^\s@]+\.[^\s@]+', '[email]', value)
    return re.sub(r'(?<!\w)\+?\d[\d .-]{7,24}\d(?!\w)', '[số riêng tư]', value)


def generate(system, payload, schema):
    if not configured():
        raise AiUnavailable()
    model = os.environ['AI_MODEL']
    body = {'systemInstruction': {'parts': [{'text': system}]},
        'contents': [{'role': 'user', 'parts': [{'text': json.dumps(payload, ensure_ascii=False)}]}],
        'generationConfig': {'temperature': 0.1, 'maxOutputTokens': 1500,
            'responseMimeType': 'application/json', 'responseJsonSchema': schema}}
    request = urllib.request.Request(f'https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent',
        data=json.dumps(body).encode(), headers={'Content-Type': 'application/json', 'x-goog-api-key': os.environ['GEMINI_API_KEY']}, method='POST')
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            raw = response.read(100001)
        if len(raw) > 100000:
            raise ValueError()
        result = json.loads(raw)
        candidate = result['candidates'][0]
        if candidate.get('finishReason') != 'STOP':
            raise ValueError()
        result = json.loads(''.join(p.get('text', '') for p in candidate['content']['parts'] if not p.get('thought')))
        if not isinstance(result, dict):
            raise ValueError()
        return result
    except Exception:
        # Provider responses/URLs can contain sensitive text: never expose or log them.
        raise AiUnavailable() from None
