const cors_proxy = require('cors-anywhere');

cors_proxy.createServer({
  originWhitelist: [],
  requireHeader: [],
  removeHeaders: ['cookie', 'cookie2'],
}).listen(8080, '0.0.0.0', () => {
  console.log('CORS Proxy running on http://localhost:8080');
});