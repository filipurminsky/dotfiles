// A "*.example.org" entry matches subdomains. Add "example.org" for the apex.
// URL regexes test the full URL. Source apps use macOS bundle identifiers.
function matches(url, { opener }, rules) {
  const host = url.hostname.toLowerCase();
  const segments = url.pathname.toLowerCase().split("/");
  const owner = segments[1] === "orgs" ? segments[2] : segments[1];

  return (rules.domains || []).some(pattern => pattern.startsWith("*.")
    ? host.endsWith(pattern.slice(1))
    : host === pattern)
    || (host === "github.com" && (rules.githubOrganizations || []).includes(owner))
    || (rules.urlRegexes || []).some(regex => regex.test(url.href))
    || Boolean(opener && (rules.sourceApps || []).includes(opener.bundleId));
}

// Finicky 4 passes this argument list to macOS open. A new launch forwards
// the URL to the selected profile even when another Brave window is active.
function braveProfile(directory) {
  return url => ({
    name: "Brave Browser",
    args: ["-n", "--args", "--profile-directory=" + directory, url.href],
  });
}

export function braveRouter({ workProfile, personalProfile, workPatterns, personalPatterns }) {
  const personal = braveProfile(personalProfile);
  return {
    defaultBrowser: personal,
    options: { logRequests: false, urlShorteners: [], checkForUpdates: false, keepRunning: true },
    handlers: [
      { match: (url, options) => matches(url, options, workPatterns),
        browser: braveProfile(workProfile) },
      { match: (url, options) => matches(url, options, personalPatterns), browser: personal },
    ],
  };
}
