const ADMIN_USER = process.env.AUTH_SINGLE_USER || "";
const ADMIN_PASS = process.env.AUTH_SINGLE_PASS || "";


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
