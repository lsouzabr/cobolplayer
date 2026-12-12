#!/usr/bin/env python3
"""COBOLify: local Spotify OAuth PKCE helper (Python standard library only)."""
import argparse
import base64
import hashlib
import json
import os
import re
import secrets
import sys
import tempfile
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import parse_qs, urlencode, urlparse
from urllib.request import Request, urlopen

REDIRECT = 'http://127.0.0.1:8888/callback'
SCOPES = 'user-read-playback-state user-modify-playback-state user-read-currently-playing playlist-read-private'
CACHE = Path.home() / '.config' / 'cobolify' / 'tokens.json'


def log(message):
    print(message, file=sys.stderr, flush=True)


def load_cache():
    if not CACHE.exists():
        return {}
    CACHE.chmod(0o600)
    return json.loads(CACHE.read_text(encoding='utf-8'))


def save_cache(tokens):
    CACHE.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    CACHE.parent.chmod(0o700)
    fd, name = tempfile.mkstemp(dir=CACHE.parent, prefix='.tokens-')
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as handle:
            json.dump(tokens, handle)
        os.replace(name, CACHE)
    finally:
        if os.path.exists(name):
            os.unlink(name)


def request_token(params):
    request = Request('https://accounts.spotify.com/api/token',
                      data=urlencode(params).encode(),
                      headers={'Content-Type': 'application/x-www-form-urlencoded'})
    with urlopen(request, timeout=30) as response:
        return json.load(response)


def oauth_login(client_id):
    verifier = secrets.token_urlsafe(64)
    state = secrets.token_hex(32)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip('=')
    result = {}

    class Callback(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            path = urlparse(self.path)
            query = parse_qs(path.query)
            if path.path != '/callback':
                self.send_error(404)
                return
            if query.get('state') != [state]:
                self.send_error(400, 'Invalid state')
                return
            if not query.get('code') and not query.get('error'):
                self.send_error(400, 'Missing authorization result')
                return
            result.update(query)
            body = b'Autorizacao recusada.' if 'error' in query else b'Callback recebido. Volte ao terminal.'
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain; charset=utf-8')
            self.send_header('Cache-Control', 'no-store')
            self.end_headers()
            self.wfile.write(body)

    params = dict(client_id=client_id, response_type='code', redirect_uri=REDIRECT,
                  code_challenge_method='S256', code_challenge=challenge, state=state, scope=SCOPES)
    with HTTPServer(('127.0.0.1', 8888), Callback) as server:
        server.timeout = 1
        log('\nAbra a URL abaixo no navegador e autorize o COBOLify:\n')
        log('https://accounts.spotify.com/authorize?' + urlencode(params))
        deadline = time.monotonic() + 300
        while not result and time.monotonic() < deadline:
            server.handle_request()
    if 'code' not in result:
        raise RuntimeError('Autorizacao recusada ou callback nao recebido.')
    return request_token(dict(grant_type='authorization_code', client_id=client_id,
                              code=result['code'][0], redirect_uri=REDIRECT, code_verifier=verifier))


def ensure_token(force=False):
    cached = load_cache()
    client_id = os.getenv('SPOTIFY_CLIENT_ID') or cached.get('client_id', '')
    if not re.fullmatch(r'[a-fA-F0-9]{32}', client_id):
        raise RuntimeError('SPOTIFY_CLIENT_ID ausente ou com formato invalido (esperados 32 caracteres hexadecimais).')
    if cached.get('client_id') != client_id:
        cached = {}
    if not force and cached.get('access_token') and cached.get('expires_at', 0) > time.time() + 60:
        return cached['access_token']
    refresh = cached.get('refresh_token') or os.getenv('SPOTIFY_REFRESH_TOKEN')
    tokens = None
    if refresh and refresh != 'null':
        try:
            tokens = request_token(dict(grant_type='refresh_token', refresh_token=refresh, client_id=client_id))
            tokens['refresh_token'] = tokens.get('refresh_token') or refresh
        except HTTPError as exc:
            error = json.loads(exc.read()).get('error')
            if error != 'invalid_grant':
                raise RuntimeError(f'Spotify recusou a renovacao: HTTP {exc.code} ({error}).') from None
            log('Refresh token invalido ou revogado. Nova autorizacao necessaria.')
    if tokens is None:
        tokens = oauth_login(client_id)
    if not tokens.get('access_token') or not tokens.get('refresh_token'):
        raise RuntimeError('Resposta do Spotify sem os tokens esperados.')
    tokens['client_id'] = client_id
    tokens['expires_at'] = time.time() + int(tokens['expires_in'])
    save_cache(tokens)
    return tokens['access_token']


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--access-token', action='store_true', help='emit access token to stdout; use only in command substitution')
    parser.add_argument('--refresh', action='store_true', help='force renewal even if the cached access token is valid')
    args = parser.parse_args()
    try:
        token = ensure_token(args.refresh)
        if args.access_token:
            print(token)
        else:
            log('TOKENS CONFIGURADOS COM SUCESSO')
    except HTTPError as exc:
        log(f'ERRO: Spotify retornou HTTP {exc.code}. Confira Client ID e autorizacao.')
        return 1
    except (OSError, URLError, RuntimeError, ValueError, KeyError) as exc:
        log(f'ERRO: {exc}')
        return 1
    except KeyboardInterrupt:
        log('Autorizacao cancelada.')
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
