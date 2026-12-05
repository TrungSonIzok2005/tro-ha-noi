"""Optional Groq/Gemini adapters. Keys stay server-side; no tools or private ledgers."""
import copy
import json
import os
import re
import urllib.error
import urllib.request


class AiUnavailable(Exception):
    def __init__(self, code='unavailable'):
        super().__init__()
        self.code = code


def provider_error(error):
    """Return only an allowlisted diagnosis, never provider text or credentials."""
    code = {400: 'bad_request', 401: 'invalid_key', 403: 'permission_denied',
        404: 'model_not_found', 429: 'quota_exceeded'}.get(error.code, 'provider_unavailable')
    try:
        body = json.loads(error.read(16000)).get('error', {})
        message = str(body.get('message', '')).lower()
        reasons = {d.get('reason') for d in body.get('details', []) if isinstance(d, dict) and isinstance(d.get('reason'), str)}
        if reasons & {'API_KEY_INVALID', 'API_KEY_EXPIRED', 'API_KEY_NOT_FOUND'} or 'api key not valid' in message:
            code = 'invalid_key'
        elif 'location is not supported' in message or 'free tier is not available' in message:
            code = 'region_unavailable'
    except Exception:
        pass
    finally:
        error.close()
    return code


def provider():
    return os.environ.get('AI_PROVIDER', 'gemini').strip().lower()


def provider_label():
    return {'groq': 'Groq', 'gemini': 'Gemini'}.get(provider(), 'AI')


def model():
    return os.environ.get('AI_MODEL', '').strip()


def configured():
    key = {'gemini': 'GEMINI_API_KEY', 'groq': 'GROQ_API_KEY'}.get(provider())
    pattern = r'[A-Za-z0-9._-]{1,80}(?:/[A-Za-z0-9._-]{1,80})?' if provider() == 'groq' else r'[A-Za-z0-9._-]{1,80}'
    return bool(key and os.environ.get(key, '').strip() and re.fullmatch(pattern, model()))


def strict_schema(schema):
    schema = copy.deepcopy(schema)
    def close(value):
        if isinstance(value, dict):
            if value.get('type') == 'object':
                value['additionalProperties'] = False
                value['required'] = list(value.get('properties', {}))
            for child in value.values():
                close(child)
        elif isinstance(value, list):
            for child in value:
                close(child)
    close(schema)
    return schema


def redact(value):
    value = re.sub(r'[^\s@]+@[^\s@]+\.[^\s@]+', '[email]', value)
    return re.sub(r'(?<!\w)\+?\d[\d .-]{7,24}\d(?!\w)', '[số riêng tư]', value)


def generate(system, payload, schema):
    if not configured():
        raise AiUnavailable('not_configured')
    if provider() == 'groq':
        body = {'model': model(), 'messages': [{'role': 'system', 'content': system},
            {'role': 'user', 'content': json.dumps(payload, ensure_ascii=False)}],
            'temperature': 0.1, 'max_completion_tokens': 2000,
            'response_format': {'type': 'json_schema', 'json_schema': {'name': 'housing_response', 'strict': True, 'schema': strict_schema(schema)}}}
        if model().startswith('openai/gpt-oss-'):
            body['reasoning_effort'] = 'low'
            body['include_reasoning'] = False
        request = urllib.request.Request('https://api.groq.com/openai/v1/chat/completions', data=json.dumps(body).encode(),
            headers={'Content-Type': 'application/json', 'Authorization': 'Bearer ' + os.environ['GROQ_API_KEY'].strip(),
                'User-Agent': 'TroHaNoi/1.0'}, method='POST')
    else:
        body = {'systemInstruction': {'parts': [{'text': system}]},
            'contents': [{'role': 'user', 'parts': [{'text': json.dumps(payload, ensure_ascii=False)}]}],
            'generationConfig': {'temperature': 0.1, 'maxOutputTokens': 1500,
                'responseMimeType': 'application/json', 'responseJsonSchema': schema}}
        request = urllib.request.Request(f'https://generativelanguage.googleapis.com/v1beta/models/{model()}:generateContent',
            data=json.dumps(body).encode(), headers={'Content-Type': 'application/json', 'x-goog-api-key': os.environ['GEMINI_API_KEY'].strip()}, method='POST')
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            raw = response.read(100001)
        if len(raw) > 100000:
            raise ValueError()
        result = json.loads(raw)
        if provider() == 'groq':
            choice = result['choices'][0]
            if choice.get('finish_reason') != 'stop':
                raise AiUnavailable('output_incomplete')
            # Only the final answer is accepted; reasoning/tool fields are never returned.
            result = json.loads(choice['message']['content'])
        else:
            candidate = result['candidates'][0]
            if candidate.get('finishReason') != 'STOP':
                raise AiUnavailable('output_incomplete')
            result = json.loads(''.join(p.get('text', '') for p in candidate['content']['parts'] if not p.get('thought')))
        if not isinstance(result, dict):
            raise ValueError()
        return result
    except AiUnavailable:
        raise
    except urllib.error.HTTPError as error:
        raise AiUnavailable(provider_error(error)) from None
    except (TimeoutError, urllib.error.URLError):
        raise AiUnavailable('connection_failed') from None
    except (ValueError, KeyError, TypeError, IndexError):
        raise AiUnavailable('invalid_response') from None
    except Exception:
        # Provider responses/URLs can contain sensitive text: never expose or log them.
        raise AiUnavailable() from None
