const SINGLE_USER = process.env.AUTH_SINGLE_USER.trim().toLowerCase() || "";
const SINGLE_PASS = process.env.AUTH_SINGLE_PASS || "";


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

function single_only(r) {
    const creds = get_credentials(r);
    if (!creds) {
        r.headersOut['WWW-Authenticate'] = 'Basic realm="Restricted Area"';
        return r.return(401, 'Unauthorized\n');
    }
    // дальше своя проверка, например против секрета из env:
    if (creds.user.trim().toLowerCase() === SINGLE_USER && creds.pass === SINGLE_PASS && SINGLE_PASS && SINGLE_PASS) {
        return r.return(200, 'OK\n');
    }
    return r.return(401, 'Unauthorized\n');
}

export default { single_only };
