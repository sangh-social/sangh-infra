// Runs at CloudFront for every request, before it reaches the API.
import cf from 'cloudfront';

const store = cf.kvs();

// Our own tools call the function's address instead. The API refuses these paths too,
// so this is the first of two checks.
function isInternal(uri) {
  let path = uri;
  try {
    path = decodeURIComponent(uri);
  } catch (e) {
    // Not valid encoding: check it as it came.
  }
  return /^\/+internal(\/|$)/i.test(path);
}

async function handler(event) {
  const request = event.request;
  if (isInternal(request.uri)) {
    return { statusCode: 404, statusDescription: 'Not Found' };
  }
  try {
    // Replaces anything the caller sent under this name.
    request.headers['x-origin-secret'] = { value: await store.get('ORIGIN_SECRET') };
  } catch (e) {
    // `make secrets` has not stored it yet. Without it the API would refuse anyway.
    return { statusCode: 503, statusDescription: 'Service Unavailable' };
  }
  return request;
}
