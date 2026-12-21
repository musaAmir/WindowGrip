const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.join(__dirname, '../../website');
const script = fs.readFileSync(path.join(root, 'feedback/feedback.js'), 'utf8');
const page = fs.readFileSync(path.join(root, 'feedback/index.html'), 'utf8');
const home = fs.readFileSync(path.join(root, 'index.html'), 'utf8');

async function load(config) {
  const elements = {};
  for (const match of (page + home).matchAll(/<[^>]+\bid="([^"]+)"[^>]*>/g)) {
    elements[match[1]] = { hidden: match[0].includes('hidden'), addEventListener(event, fn) { this[event] = fn; } };
  }
  const topic = elements.topic;
  topic.selectedIndex = 0;
  topic.value = 'Bug report';
  const document = {
    querySelector: selector => selector === 'main.feedback' ? {} : elements['feedback-link'],
    getElementById: id => elements[id]
  };
  await vm.runInNewContext(script, { document, fetch: async () => ({ok: !!config, json: async () => config}) });
  return elements;
}

test('disabled and unavailable channels do not advertise dead links', async () => {
  for (const config of [null, {}, {email:'unsafe@example.org?bcc=x', publicIssues:true, githubRepository:'https://example.org'}]) {
    const e = await load(config);
    assert.ok(e['feedback-link'].hidden && e.email.hidden && e.issues.hidden);
  }
});

test('email topics open editable drafts without public tracker links', async () => {
  const email = 'feedback+mac@example.org';
  const e = await load({email, publicIssues:false, githubRepository:'owner/App'});
  assert.ok(!e['feedback-link'].hidden && !e.email.hidden && e.issues.hidden);
  assert.equal(e.address.textContent,email);
  for (const [i, match] of Array.from(page.matchAll(/<option>([^<]+)<\/option>/g)).entries()) {
    e.topic.selectedIndex = i;
    e.topic.value = match[1];
    e.topic.change();
    const url = new URL(e.draft.href);
    assert.equal(url.protocol, 'mailto:');
    assert.equal(url.pathname, email);
    assert.equal(url.searchParams.get('subject'), 'WindowGrip — ' + match[1]);
    if (i===0) assert.match(url.searchParams.get('body'), /Steps to reproduce/);
    if (i===1) assert.match(url.searchParams.get('body'), /How could WindowGrip help/);
    if (i===2) assert.equal(url.searchParams.get('body'), '');
  }
});

test('public tracker works with or without email', async () => {
  for (const email of ['', 'feedback@example.org']) {
    const e = await load({email, publicIssues:true, githubRepository:'owner/App'});
    assert.ok(!e['feedback-link'].hidden && !e.issues.hidden);
    assert.equal(e.email.hidden, !email);
    assert.equal(e.tracker.href,'https://github.com/owner/App/issues/new/choose');
  }
});
