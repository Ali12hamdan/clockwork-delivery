import http from 'k6/http';
import { check } from 'k6';
import { Trend } from 'k6/metrics';

const duration = __ENV.PROFILE === 'smoke' ? '10s' : '30s';
const rate = 20;
const times = { python: new Trend('python_ms', true), go: new Trend('go_ms', true) };
const ports = { python: __ENV.PYTHON_PORT || '5000', go: __ENV.GO_PORT || '8080' };
export const options = {
  scenarios: {
    paired: { executor: 'constant-arrival-rate', duration, rate, timeUnit: '1s',
              preAllocatedVUs: 4, maxVUs: 10 },
  },
  summaryTrendStats: ['med', 'p(95)', 'p(99)'],
  thresholds: {
    checks: ['rate==1'],
    http_req_failed: ['rate==0'],
    dropped_iterations: ['count==0'],
    python_ms: ['p(95)<100'],
    go_ms: ['p(95)<100'],
  },
};

export default function () {
  const responses = http.batch(Object.keys(ports).map(name => ({
    method: 'GET', url: 'http://127.0.0.1:' + ports[name] + '/api/time',
    params: { timeout: '2s', tags: { service: name } },
  })));
  Object.keys(ports).forEach((name, i) => {
    const response = responses[i];
    times[name].add(response.timings.duration);
    check(response, {
      'valid time response': r => r.status === 200 && r.json('service') === name &&
        r.json('timezone') === 'Europe/Moscow' && /^\d\d:\d\d:\d\d$/.test(r.json('time')),
    });
  });
}

export function handleSummary(data) {
  const m = data.metrics;
  const report = {
    duration, pairsPerSecond: rate, requests: m.http_reqs.values.count,
    errors: m.http_req_failed.values.passes, checksFailed: m.checks.values.fails,
    dropped: m.dropped_iterations.values.count,
    python: m.python_ms.values, go: m.go_ms.values,
  };
  const output = JSON.stringify(report, null, 2) + '\n';
  return {stdout: output, ['build/' + (__ENV.RUN || 'sample') + '.json']: output};
}
