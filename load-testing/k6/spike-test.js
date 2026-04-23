/**
 * k6 Spike Test — Tests HPA response to sudden traffic spike
 *
 * Simulates a sudden flash crowd — 0 to 100 users instantly.
 * Great for demonstrating fast scale-up behavior config in HPA.
 *
 * Usage:
 *   k6 run load-testing/k6/spike-test.js -e APP_URL=http://<your-app-url>
 */

import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate } from 'k6/metrics';

const errorRate = new Rate('error_rate');

export const options = {
    stages: [
        { duration: '30s', target: 2   },  // Baseline
        { duration: '10s', target: 100 },  // Instant spike!
        { duration: '5m',  target: 100 },  // Sustain spike
        { duration: '10s', target: 2   },  // Drop back
        { duration: '3m',  target: 2   },  // Recovery
    ],
    thresholds: {
        'http_req_duration': ['p(99)<5000'],
        'error_rate':        ['rate<0.10'],
    },
};

const APP_URL = __ENV.APP_URL || 'http://localhost:80';

export default function () {
    const res = http.get(`${APP_URL}/cpu-burn?duration=1&intensity=60`);

    const ok = check(res, {
        'status is 200': (r) => r.status === 200,
        'response time < 3s': (r) => r.timings.duration < 3000,
    });

    errorRate.add(!ok);
    sleep(0.1);
}
