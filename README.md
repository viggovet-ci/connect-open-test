# connect-open-test

Timed first open of the published viggoVet Connect build on GitHub-hosted runners (Intel macOS and Windows). It downloads only the public build from the update feed given as the `feed_url` input of a manual run, checks its sha512 and signature, and fails if the first window takes more than 5 s. No code lives here.
