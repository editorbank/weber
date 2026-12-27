const LOGIN_FIELD = process.env.LOGIN_FIELD || 'user';
const PASSWORD_FIELD = process.env.PASSWORD_FIELD || 'password';
const LOGIN_PATH = process.env.LOGIN_PATH || '/login';
const SEMA_USER_HEADER = process.env.SEMA_USER_HEADER || 'X-User';
const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

function auth_authorization(r) {
    return r.variables['login_basic'] || '';
}

function escape_html(s) {
    return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;')
        .replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}

function base64(s) {
    const bytes = Buffer.from(s, 'utf8');
    let out = '';
    for (let i = 0; i < bytes.length; i += 3) {
        const b0 = bytes[i];
        const b1 = i + 1 < bytes.length ? bytes[i + 1] : 0;
        const b2 = i + 2 < bytes.length ? bytes[i + 2] : 0;
        out += B64[b0 >> 2];
        out += B64[((b0 & 3) << 4) | (b1 >> 4)];
        out += i + 1 < bytes.length ? B64[((b1 & 15) << 2) | (b2 >> 6)] : '=';
        out += i + 2 < bytes.length ? B64[b2 & 63] : '=';
    }
    return out;
}

function decode_component(s) {
    return decodeURIComponent(s.replace(/\+/g, ' '));
}

function parse_body(body) {
    const fields = {};
    const parts = String(body || '').split('&');
    for (let i = 0; i < parts.length; i++) {
        if (!parts[i]) {
            continue;
        }
        const eq = parts[i].indexOf('=');
        const key = eq < 0 ? parts[i] : parts[i].slice(0, eq);
        const value = eq < 0 ? '' : parts[i].slice(eq + 1);
        try {
            fields[decode_component(key)] = decode_component(value);
        } catch (e) {
            fields[decode_component(key)] = eq < 0 ? '' : value;
        }
    }
    return fields;
}

function get_return(r) {
    const value = r.args && r.args['return'] ? r.args['return'] : '';
    return value[0] === '/' && value[1] !== '/' && value.slice(0, 2) !== '/\\' ? value : '/';
}

function safe_return(value) {
    return value && value[0] === '/' && value[1] !== '/' && value.slice(0, 2) !== '/\\' ? value : '/';
}

function form(r, status, ret) {
    const html = '<!doctype html><html><head><meta charset="utf-8">'
        + '<title>Sign in</title>'
        + '<style>body{font-family:sans-serif;max-width:24rem;margin:4rem auto;padding:0 1rem}'
        + 'label{display:block;margin:.8rem 0 .3rem}input{width:100%;box-sizing:border-box;padding:.5rem}'
        + 'button{margin-top:1.2rem;padding:.5rem 1.2rem}</style></head><body>'
        + '<h1>Sign in</h1>'
        + '<form method="post" action="' + escape_html(LOGIN_PATH) + '">'
        + '<input type="hidden" name="return" value="' + escape_html(ret) + '">'
        + '<label for="u">User</label>'
        + '<input id="u" name="' + escape_html(LOGIN_FIELD) + '" autocomplete="username" required>'
        + '<label for="p">Password</label>'
        + '<input id="p" type="password" name="' + escape_html(PASSWORD_FIELD) + '" autocomplete="current-password" required>'
        + '<button type="submit">Login</button></form></body></html>';
    r.headersOut['Content-Type'] = 'text/html; charset=utf-8';
    r.return(status, html);
}

function relay_cookie(r, resp) {
    const cookie = resp.headersOut && resp.headersOut['Set-Cookie'];
    if (cookie) {
        r.headersOut['Set-Cookie'] = cookie;
    }
}

function login(r) {
    if (r.method === 'GET') {
        form(r, 200, get_return(r));
        return;
    }
    if (r.method !== 'POST') {
        form(r, 401, '/');
        return;
    }

    const body = r.requestBody !== undefined && r.requestBody !== null
        ? String(r.requestBody)
        : String(r.variables['request_body'] || '');
    const fields = parse_body(body);
    const user = fields[LOGIN_FIELD] || '';
    const pass = fields[PASSWORD_FIELD] || '';
    const ret = safe_return(fields['return'] || '');

    if (!user || !pass) {
        form(r, 401, ret);
        return;
    }

    r.variables['login_basic'] = 'Basic ' + base64(user + ':' + pass);
    r.variables['login_user'] = user;

    try {
        r.subrequest('/auth_author', { method: 'GET' }, function(auth_resp) {
            if (auth_resp.status !== 200) {
                form(r, 401, ret);
                return;
            }
            try {
                r.subrequest('/sema_create', { method: 'GET' }, function(create_resp) {
                    if (create_resp.status !== 200) {
                        r.return(503);
                        return;
                    }
                    relay_cookie(r, create_resp);
                    r.return(302, ret);
                });
            } catch (e) {
                r.return(503);
            }
        });
    } catch (e) {
        r.return(503);
    }
}

function logout(r) {
    try {
        r.subrequest('/sema_forget', { method: 'GET' }, function(resp) {
            relay_cookie(r, resp);
            r.return(302, LOGIN_PATH);
        });
    } catch (e) {
        r.return(302, LOGIN_PATH);
    }
}

export default { auth_authorization, login, logout };
