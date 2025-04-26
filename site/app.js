'use strict';

const $ = selector => document.querySelector(selector);
const clock = $('#clock');
const zone = { timeZone: 'Europe/Moscow' };
const day = new Intl.DateTimeFormat('en-GB', { ...zone, dateStyle: 'full' });
let twelve = false;
function tick() {
  const now = new Date();
  clock.textContent = now.toLocaleTimeString('en-US', { ...zone, hour12: twelve, timeStyle: 'medium' });
  clock.dateTime = now.toISOString();
  $('#day').textContent = day.format(now);
}
$('#switch').onclick = () => {
  twelve = !twelve;
  clock.classList.toggle('twelve', twelve);
  $('#switch').setAttribute('aria-pressed', twelve);
  $('#switch').textContent = twelve ? '24-hour' : '12-hour';
  tick();
};
tick();
setInterval(tick, 1000);

function choices(id, render) {
  const items = Array.from(document.querySelectorAll(id + ' .choice button'));
  items.forEach((button, index) => {
    button.onclick = () => {
      items.forEach(item => item.setAttribute('aria-pressed', item === button));
      render(index);
    };
  });
  render(items.findIndex(item => item.getAttribute('aria-pressed') === 'true'));
}

const insights = [
  'Flask called Go over HTTP. The nested server span confirms that Go received this request.',
  'The client call failed before it reached Go. The Go span disappeared, even though Flask’s own health endpoint still returned 200.',
  'After restarting Go, all three spans returned. The comparison succeeded ten seconds before Prometheus cleared its alert.'
];
choices('#trace', index => {
  const { trace, spans } = evidence.traces[index];
  const pct = value => 100 * value / spans[0].duration;
  $('#status').textContent = index === 1 ? '502 Bad Gateway' : '200 OK';
  $('#status').classList.toggle('failed', index === 1);
  $('#trace-id').textContent = 'Trace ' + trace;
  $('#insight').textContent = insights[index];
  $('#spans').innerHTML = spans.map(span => `
    <div class="span">
      <div><small>${span.service}</small><code>${span.name}</code></div>
      <div class="track"><div style="width:${pct(span.duration)}%;margin-left:${pct(span.offset)}%"></div></div>
      <code>${(span.duration/1000).toFixed(3)} ms</code>
    </div>`).join('');
});

$('#requests').textContent = evidence.trials.reduce((n, trial) => n + trial.requests, 0).toLocaleString('en-US');
choices('#performance', index => {
  const key = ['med', 'p(95)', 'p(99)'][index];
  const percentile = [50, 95, 99][index];
  const limit = Math.ceil(Math.max(...evidence.trials.flatMap(t => [t.python[key], t.go[key]])));
  $('#results').innerHTML = evidence.trials.map((trial, i) => {
    const row = (name, value, type) => `
      <div class="row"><span>${name}</span><strong>${value.toFixed(2)} ms</strong></div>
      <div class="track ${type}"><div style="width:${100 * value / limit}%"></div></div>`;
    return `<div class="trial">RUN 0${i+1}${row('Flask',trial.python[key],'python') }${row('Go',trial.go[key],'go')}</div>`;
  }).join('');
  $('#explain').textContent = `In each trial, ${percentile}% of request durations fell at or below the displayed time. All bars use a 0–${limit} ms scale. These measurements describe this local workload.`;
});

const groups = document.querySelectorAll('.questions');
choices('#engineering', selected => {
  groups.forEach((group, i) => { group.hidden = i !== selected; });
});
