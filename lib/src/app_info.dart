// Build-time facts about the app.

/// Set at build time with --dart-define=APP_VERSION=x.y.z[.n] from VERSION.
const appVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '__VERSION__',
);

const repoSlug = 'ChoiceZero/QuickeR-Flutter';
const repoUrl = 'https://github.com/$repoSlug';
const issuesUrl = '$repoUrl/issues';
const licenseUrl = '$repoUrl/blob/main/LICENSE';
const releasesApiUrl =
    'https://api.github.com/repos/$repoSlug/releases?per_page=20';
const webAppUrl = 'https://choicezero.github.io/QuickeR-Web/';
const coffeeUrl = 'https://www.buymeacoffee.com/choicezero';
const sponsorsUrl = 'https://github.com/sponsors/ChoiceZero';
const authorUrl = 'https://github.com/ChoiceZero';
