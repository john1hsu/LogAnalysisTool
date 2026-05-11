#!/usr/bin/env node
/**
 * Local CORS proxy for Ollama.
 * Listens on http://localhost:11435 and forwards requests to http://localhost:11434.
 * Adds Access-Control-Allow-Private-Network: true so Chrome allows HTTPS pages
 * to call this localhost endpoint.
 * Automatically launches `ollama serve` if Ollama is not already running.
 *
 * Usage: node scripts/ollama-proxy.js
 */

const http = require('http');
const { spawn } = require('child_process');

const PROXY_PORT = 11435;
const OLLAMA_HOST = 'localhost';
const OLLAMA_PORT = 11434;
const SF_ORIGIN = 'https://boozallenhamiltion-dev-ed.develop.my.salesforce.com';
const SF_LIGHTNING_ORIGIN = 'https://boozallenhamiltion-dev-ed.develop.lightning.force.com';

function launchOllama() {
    return new Promise((resolve) => {
        // Check if Ollama is already responding
        const check = http.get(`http://${OLLAMA_HOST}:${OLLAMA_PORT}/`, (res) => {
            console.log('[ollama] Already running');
            res.resume();
            resolve();
        });
        check.on('error', () => {
            console.log('[ollama] Not running — launching `ollama serve`...');
            const ollamaEnv = {
                ...process.env,
                OLLAMA_ORIGINS: `${SF_ORIGIN},${SF_LIGHTNING_ORIGIN}`
            };
            const proc = spawn('ollama', ['serve'], {
                env: ollamaEnv,
                stdio: ['ignore', 'pipe', 'pipe'],
                detached: false
            });
            proc.stdout.on('data', (d) => process.stdout.write(`[ollama] ${d}`));
            proc.stderr.on('data', (d) => process.stderr.write(`[ollama] ${d}`));
            proc.on('error', (err) => {
                console.error(`[ollama] Failed to launch: ${err.message}. Is ollama installed and on PATH?`);
            });

            // Wait until Ollama is accepting connections
            let attempts = 0;
            const poll = setInterval(() => {
                attempts++;
                const ping = http.get(`http://${OLLAMA_HOST}:${OLLAMA_PORT}/`, (res) => {
                    res.resume();
                    clearInterval(poll);
                    console.log('[ollama] Ready');
                    resolve();
                });
                ping.on('error', () => {
                    if (attempts >= 30) {
                        clearInterval(poll);
                        console.error('[ollama] Timed out waiting for Ollama to start');
                        resolve();
                    }
                });
            }, 1000);
        });
        check.end();
    });
}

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

launchOllama().then(() => {
    server.listen(PROXY_PORT, '127.0.0.1', () => {
        console.log(`Ollama proxy running on http://localhost:${PROXY_PORT}`);
        console.log(`Forwarding to http://${OLLAMA_HOST}:${OLLAMA_PORT}`);
        console.log('Access-Control-Allow-Private-Network: true enabled');
    });
});
