#!/usr/bin/env node
// Writes the static parity server's account password (environment or ~/.secrets, PLAYARR_PARITY_STATIC_PASSWORD) to a pipe for a
// sign-in script: PW=$(node static-password.mjs). Refuses a terminal, so it is never shown.
import { readSecrets } from "./dpad-account.mjs";

const password = readSecrets().PLAYARR_PARITY_STATIC_PASSWORD;
if (process.stdout.isTTY) { console.error("static-password: refusing to print to a terminal"); process.exit(2); }
if (!password) { console.error("PLAYARR_PARITY_STATIC_PASSWORD missing (environment or ~/.secrets)"); process.exit(2); }
process.stdout.write(password);
