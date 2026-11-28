// Сдвиг фазы в секундах: при 0 смена режима происходит на границе
// чётной/нечётной минуты UTC, при 30 — на 30-й секунде минуты.
const PHASE = Number(process.env.CYCLE_PHASE_SECONDS || 0);

function cycle_status(r) {
    const t = Math.floor(Date.now() / 1000 + PHASE) % 120;
    return t < 60 ? 200 : 401;
}

function cycle(r) {
    const code = status(r);
    r.status = code;
    r.headersOut['Content-Type'] = 'text/html';
    if (code === 401) {
        r.headersOut['WWW-Authenticate'] = 'Basic realm="Restricted Area"';
    }
    r.return(code, code === 200 ? 'OK\n' : 'Unauthorized\n');
    /* или так
    r.sendHeader(); // <-- вот этого не забывать!!!
    r.send(code === 200 ? 'OK\n' : 'Unauthorized\n');
    r.finish();
    */
}

function get_credentials(r) {
    const auth = r.headersIn['Authorization'];
    if (!auth || !auth.startsWith('Basic ')) {
        return null;
    }
    const decoded = atob(auth.slice(6));
    //const decoded = String.bytesFrom(auth.slice(6), 'base64').toString('utf-8');
    const idx = decoded.indexOf(':');
    if (idx < 0) {
        return null;
    }
    return { user: decoded.slice(0, idx), pass: decoded.slice(idx + 1) };
}

const ADMIN_USER = process.env.AUTH_SINGLE_USER || "";
const ADMIN_PASS = process.env.AUTH_SINGLE_PASS || "";

function admin_only(r) {
    const creds = get_credentials(r);
    if (!creds) {
        r.headersOut['WWW-Authenticate'] = 'Basic realm="Restricted Area"';
        return r.return(401, 'Unauthorized\n');
    }
    // дальше своя проверка, например против секрета из env:
    if (creds.user === ADMIN_USER && creds.pass === ADMIN_PASS && ADMIN_PASS && ADMIN_PASS) {
        return r.return(200, 'OK\n');
    }
    return r.return(401, 'Unauthorized\n');
}

export default { admin_only, cycle_status, cycle };
