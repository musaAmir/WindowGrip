(async () => {
  const page = document.querySelector('main.feedback');
  const footer = document.querySelector('#feedback-link');
  try {
    const response = await fetch('/feedback/config.json', {cache: 'no-cache'});
    if (!response.ok) return;
    const {email, githubRepository, publicIssues} = await response.json();
    const mail = typeof email === 'string' && /^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$/i.test(email);
    const github = publicIssues === true && typeof githubRepository === 'string'
      && /^[a-z0-9-]+\/[a-z0-9_.-]+$/i.test(githubRepository);
    if (!mail && !github) return;
    if (footer) footer.hidden = false;
    if (!page) return;
    const get = id => document.getElementById(id);
    get('unavailable').hidden = true;
    if (mail) {
      get('email').hidden = false;
      get('address').textContent = email;
      const topic = get('topic');
      const prompts = [
        'What happened?\r\n\r\nWhat did you expect?\r\n\r\nSteps to reproduce:\r\n\r\nWindowGrip and macOS versions (optional):',
        'What would you like to do?\r\n\r\nHow could WindowGrip help?',
        ''
      ];
      function updateDraft() {
        const subject = encodeURIComponent('WindowGrip — ' + topic.value);
        const body = encodeURIComponent(prompts[topic.selectedIndex]);
        get('draft').href = 'mailto:' + email.replaceAll('%', '%25') + '?subject=' + subject + '&body=' + body;
      }
      topic.addEventListener('change', updateDraft);
      updateDraft();
    }
    if (github) {
      get('issues').hidden = false;
      get('tracker').href = 'https://github.com/' + githubRepository + '/issues/new/choose';
    }
  } catch {
    // Keep unavailable links hidden if the configuration cannot be loaded.
  }
})();
