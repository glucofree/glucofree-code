// SPDX-License-Identifier: GPL-3.0-only

import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';
import { configFromEnv, createCgmServer } from './index.mjs';
import { sessionsFromEnv } from './sessions.mjs';
import { createMealHandler } from './meal-api.mjs';

const httpOptions = { headersTimeout: 15_000, requestTimeout: 45_000, connectionsCheckingInterval: 5_000 };
const common = {
  'Cache-Control': 'no-store',
  'X-Content-Type-Options': 'nosniff',
  'Referrer-Policy': 'no-referrer',
  'Content-Security-Policy': "default-src 'none'; frame-ancestors 'none'",
};

function json(req, res, status, data) {
  return res.writeHead(status, { ...common, 'Content-Type': 'application/json' })
    .end(req.method === 'HEAD' ? undefined : JSON.stringify(data));
}

// Reference copy: the deployed service (landing page + backend on Render,
// glucofree.onrender.com) lives in the glucofree/glucofree repository.
// This copy serves only the backend API, never static site files.
function serveFallback(req, res) {
  const path = req.url.split('?')[0];
  if (path === '/healthz') {
    if (req.method !== 'GET' && req.method !== 'HEAD') {
      return res.writeHead(405, { ...common, Allow: 'GET, HEAD' }).end();
    }
    return res.writeHead(204, common).end();
  }
  if (path.startsWith('/api/')) {
    const unavailable = path.startsWith('/api/cgm/');
    return json(req, res, unavailable ? 503 : 404, {
      error: unavailable ? 'service_unavailable' : 'not_found',
    });
  }
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    return res.writeHead(405, { ...common, Allow: 'GET, HEAD' }).end();
  }
  if (path === '/') {
    return json(req, res, 200, { service: 'glucofree-backend', status: 'ok' });
  }
  return json(req, res, 404, { error: 'not_found' });
}

export function createHostedServer(env, fetchProvider = fetch) {
  const meals = createMealHandler(env, fetchProvider);
  const servePublic = (req, res) => {
    const path = req.url.split('?')[0];
    if (path === '/api/meals/status' || path === '/api/meals/recognize') return meals(req, res);
    return serveFallback(req, res);
  };
  if (!env.DEXCOM_CLIENT_ID && !env.DEXCOM_CLIENT_SECRET) {
    // Health and meal endpoints can launch before Dexcom OAuth is configured
    // with the assigned hostname.
    return createServer(httpOptions, servePublic);
  }
  const config = configFromEnv({
    ...env,
    CGM_PUBLIC_ORIGIN: env.CGM_PUBLIC_ORIGIN || env.RENDER_EXTERNAL_URL,
    CGM_APP_PATH: '/',
  });
  const store = sessionsFromEnv(env, config.origin + ':' + config.mode);
  return createCgmServer(config, fetchProvider, servePublic, store, httpOptions);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  createHostedServer(process.env)
    .listen(Number(process.env.PORT || 8080), process.env.HOST || '127.0.0.1');
}
