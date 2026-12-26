- The server no longer refuses current packaged Web, webOS, Tizen, iOS and tvOS apps with `426 Upgrade Required`: their
  minimum supported versions were set above the released version. A test now keeps every floor at or below the release.
- The sign-in page of the packaged Web apps asks for a newer package when the server refuses the app version, instead of
  reporting a wrong username or password.
