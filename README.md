# connect-open-test

Timed first open of the published viggoVet Connect build on GitHub-hosted runners (Intel macOS and Windows). It downloads only the public build from the update feed named in the repository variables `CONNECT_FEED_URL_STAGING` / `CONNECT_FEED_URL_PRODUCTION`, checks its sha512 and signature, and fails if the first window takes more than 5 s. No code lives here.
