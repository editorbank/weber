// Сдвиг фазы в секундах: при 0 смена режима происходит на границе
// чётной/нечётной минуты UTC, при 30 — на 30-й секунде минуты.
const PHASE = Number(process.env.CYCLE_PHASE_SECONDS || 0);

function cycle_status(r) {
    const t = Math.floor(Date.now() / 1000 + PHASE) % 120;
    return t < 60 ? 200 : 401;
}

function cycle(r) {
    const code = cycle_status(r);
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

export default { cycle_status, cycle };
