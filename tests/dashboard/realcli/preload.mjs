// test only: the two services netlify-cli calls by fixed address go to the mock as well
const real = globalThis.fetch;
globalThis.fetch = (input, init) => {
  const url = new URL(typeof input === 'string' || input instanceof URL ? input : input.url);
  if (url.hostname === 'api.netlifysdk.com' || url.hostname === 'analytics.services.netlify.com') {
    const to = new URL(process.env.NETLIFY_API_URL);
    const prefix = url.hostname.startsWith('analytics') ? '/analytics' : '';
    return real(to.origin + prefix + url.pathname + url.search, init);
  }
  return real(input, init);
};
