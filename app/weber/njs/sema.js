function api_key(r) {
    return process.env.SEMA_API_KEY || '';
}

export default { api_key };
