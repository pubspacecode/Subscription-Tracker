import { verifyEvidence } from '../index.mjs';

const buckets = new Map();

export const config = {
  api: { bodyParser: { sizeLimit: '256kb' } },
  maxDuration: 30,
};

export default async function handler(request, response) {
  response.setHeader('Cache-Control', 'no-store');
  response.setHeader('X-Content-Type-Options', 'nosniff');
  response.setHeader('Content-Type', 'application/json');

  if (request.method !== 'POST') {
    response.setHeader('Allow', 'POST');
    return response.status(405).json({ error: 'Method not allowed' });
  }

  const forwarded = request.headers['x-forwarded-for'];
  const ip = (Array.isArray(forwarded) ? forwarded[0] : forwarded)
    ?.split(',')[0]
    .trim() || request.socket?.remoteAddress || 'unknown';
  const now = Date.now();
  if (buckets.size > 10000) {
    for (const [key, bucket] of buckets) {
      if (bucket.until < now) buckets.delete(key);
    }
  }
  const existing = buckets.get(ip);
  const bucket = !existing || existing.until < now
    ? { count: 0, until: now + 60000 }
    : existing;
  if (buckets.size >= 10000 && !buckets.has(ip)) {
    return response.status(429).json({ error: 'Try again later' });
  }
  buckets.set(ip, bucket);
  if (++bucket.count > 60) {
    return response.status(429).json({ error: 'Try again later' });
  }

  const evidence = request.body;
  if (!evidence || typeof evidence !== 'object' || Array.isArray(evidence)) {
    return response.status(400).json({ error: 'Invalid purchase evidence' });
  }
  const result = await verifyEvidence(evidence);
  return response.status(result.status).json(result.body);
}
