import http from 'k6/http';

// 20 virtual users hammering the homepage for 3 minutes
export const options = { vus: 20, duration: '3m' };

export default function () {
  // Host header: Drupal only trusts "localhost"
  http.get('http://portfolio/', { headers: { Host: 'localhost' } });
}