#!/usr/bin/env node
/**
 * Local CORS proxy for Ollama.
 * Listens on http://localhost:11435 and forwards requests to http://localhost:11434.
 * Adds Access-Control-Allow-Private-Network: true so Chrome allows HTTPS pages
 * to call this localhost endpoint.
 *
 * Usage: node scripts/ollama-proxy.js
 */

const http = require('http');

const PROXY_PORT = 11435;
const OLLAMA_HOST = 'localhost';
const OLLAMA_PORT = 11434;

const ALLOWED_ORIGIN = '*'; // Ollama itself restricts by origin; proxy is localhost-only

function setCorsHeaders(res, reqOrigin) {
    res.setHeader('Access-Control-Allow-Origin', reqOrigin || '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET,POST,PUT,PATCH,DELETE,HEAD,OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Authorization,Content-Type,Accept');
    res.setHeader('Access-Control-Allow-Private-Network', 'true');
    res.setHeader('Access-Control-Max-Age', '43200');
}

const server = http.createServer((req, res) => {
    const origin = req.headers['origin'] || '*';

    // Handle CORS preflight
    if (req.method === 'OPTIONS') {
        setCorsHeaders(res, origin);
        res.writeHead(204);
        res.end();
        return;
    }

    setCorsHeaders(res, origin);

    const forwardHeaders = { ...req.headers, host: `${OLLAMA_HOST}:${OLLAMA_PORT}` };
    delete forwardHeaders['origin'];
    delete forwardHeaders['referer'];

    const options = {
        hostname: OLLAMA_HOST,
        port: OLLAMA_PORT,
        path: req.url,
        method: req.method,
        headers: forwardHeaders
    };

    const proxyReq = http.request(options, (proxyRes) => {
        const responseHeaders = {
            ...proxyRes.headers,
            'access-control-allow-origin': origin,
            'access-control-allow-private-network': 'true'
        };
        console.log(`[proxy] ${req.method} ${req.url} → ${proxyRes.statusCode}`);
        res.writeHead(proxyRes.statusCode, responseHeaders);
        proxyRes.pipe(res, { end: true });
    });

    proxyReq.on('error', (err) => {
        console.error('Ollama unreachable:', err.message);
        res.writeHead(502);
        res.end(JSON.stringify({ error: 'Ollama unreachable: ' + err.message }));
    });

    req.pipe(proxyReq, { end: true });
});

server.listen(PROXY_PORT, '127.0.0.1', () => {
    console.log(`Ollama proxy running on http://localhost:${PROXY_PORT}`);
    console.log(`Forwarding to http://${OLLAMA_HOST}:${OLLAMA_PORT}`);
    console.log('Access-Control-Allow-Private-Network: true enabled');
});
