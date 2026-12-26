import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'

// api.cpp needs the Sailfish SDK to compile, so this checks the source: a failed settings write must never put back a
// refresh token that the server has already rotated.
const source = await readFile(new URL('../src/api.cpp', import.meta.url), 'utf8')

const body = name => {
  const start = source.indexOf(`void Api::${name}(`)
  assert.notEqual(start, -1, name)
  return source.slice(start, source.indexOf('\n}\n', start))
}

for (const name of ['refresh', 'unlockProfile']) {
  test(`${name} keeps the rotated token pair whatever the settings write does`, () => {
    const code = body(name)
    assert.match(code, /q\.refresh = o\.value/)
    assert.match(code, /\bsave\(\);/)
    assert.doesNotMatch(code, /!save\(\)|previous/)
  })
}
