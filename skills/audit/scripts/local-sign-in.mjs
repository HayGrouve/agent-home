#!/usr/bin/env node
// Signs invented people in to a throwaway clone of a Convex + Clerk app, without Clerk.
// Usage, from the root of the clone: node local-sign-in.mjs
// It makes a signing key, replaces convex/auth.config.ts so that only that key
// is accepted, and writes audit-clerk.tsx, a stand-in for the Clerk package.
import { execFileSync } from 'node:child_process'
import { generateKeyPairSync, sign } from 'node:crypto'
import { existsSync, readdirSync, writeFileSync } from 'node:fs'

const stop = (why) => {
  console.error(`Stopped: ${why}`)
  process.exit(1)
}
if (!existsSync('convex')) stop('no convex/ folder here. Run it from the root of the clone.')
const remotes = execFileSync('git', ['remote'], { encoding: 'utf8' }).trim()
if (remotes) stop('this repository has a remote. Run it in a throwaway clone, after `git remote remove origin`.')
const env = readdirSync('.').filter((name) => /^\.env/.test(name) && !/example|sample|template/.test(name))
if (env.length) stop(`${env.join(', ')} may point at a real backend. Use a clone without env files.`)

const ISSUER = 'https://audit.invalid'
const PEOPLE = {
  a: { sub: 'user_audit_a', name: 'Audit A', email: 'audit-a@example.com' },
  b: { sub: 'user_audit_b', name: 'Audit B', email: 'audit-b@example.com' },
}

const { publicKey, privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 })
const jwk = { ...publicKey.export({ format: 'jwk' }), kid: 'audit', alg: 'RS256', use: 'sig' }
const base64url = (value) => Buffer.from(JSON.stringify(value)).toString('base64url')
const now = Math.floor(Date.now() / 1000)
const tokens = Object.fromEntries(
  Object.entries(PEOPLE).map(([key, person]) => {
    const claims = { iss: ISSUER, aud: 'convex', iat: now - 60, exp: now + 86400, email_verified: true, ...person }
    const body = `${base64url({ alg: 'RS256', typ: 'JWT', kid: 'audit' })}.${base64url(claims)}`
    return [key, `${body}.${sign('RSA-SHA256', Buffer.from(body), privateKey).toString('base64url')}`]
  }),
)

const jwks = `data:text/plain;charset=utf-8;base64,${Buffer.from(JSON.stringify({ keys: [jwk] })).toString('base64')}`
writeFileSync(
  'convex/auth.config.ts',
  `export default {
  providers: [
    {
      type: 'customJwt' as const,
      issuer: '${ISSUER}',
      jwks: '${jwks}',
      algorithm: 'RS256' as const,
      applicationID: 'convex',
    },
  ],
}
`,
)

writeFileSync(
  'audit-clerk.tsx',
  `'use client'
// Stand-in for the Clerk package in a throwaway clone. The cookie audit-user says
// who is signed in: 'a', 'b', or no cookie for signed out.
import { useEffect, useState } from 'react'
import type { ReactNode } from 'react'

const PEOPLE: Record<string, { sub: string; name: string; email: string }> = ${JSON.stringify(PEOPLE)}
const TOKENS: Record<string, string> = ${JSON.stringify(tokens)}
// Made once: like Clerk's, a user object stays the same between renders.
const USERS = Object.fromEntries(
  Object.values(PEOPLE).map((person) => [
    person.sub,
    {
      id: person.sub,
      fullName: person.name,
      firstName: person.name,
      username: null,
      imageUrl: '',
      primaryEmailAddress: { emailAddress: person.email },
      emailAddresses: [{ emailAddress: person.email }],
    },
  ]),
)

const current = () =>
  typeof document === 'undefined' ? null : (/(?:^|; )audit-user=([^;]*)/.exec(document.cookie)?.[1] ?? null)
const getToken = async () => TOKENS[current() ?? ''] ?? null
const signOut = async () => {
  document.cookie = 'audit-user=; path=/; max-age=0'
  location.assign('/')
}

export function ClerkProvider({ children }: { children: ReactNode }) {
  return <>{children}</>
}

export function useAuth() {
  const [key, setKey] = useState<string | null | undefined>(undefined)
  useEffect(() => setKey(current()), [])
  const person = key ? PEOPLE[key] : undefined
  return {
    isLoaded: key !== undefined,
    isSignedIn: key === undefined ? undefined : Boolean(person),
    userId: person?.sub ?? null,
    sessionId: person ? 'sess_audit' : null,
    sessionClaims: person ?? null,
    orgId: null,
    orgRole: null,
    has: () => false,
    getToken,
    signOut,
  }
}

export function useUser() {
  const { isLoaded, isSignedIn, userId } = useAuth()
  return { isLoaded, isSignedIn, user: userId ? USERS[userId] : null }
}

export function useClerk() {
  const toSignIn = async () => location.assign('/?audit=sign-in')
  return {
    loaded: true,
    signOut,
    openSignIn: toSignIn,
    openSignUp: toSignIn,
    redirectToSignIn: toSignIn,
    redirectToSignUp: toSignIn,
    buildSignInUrl: () => '/?audit=sign-in',
    buildSignUpUrl: () => '/?audit=sign-in',
    buildUserProfileUrl: () => '/?audit=profile',
  }
}

export function SignedIn({ children }: { children: ReactNode }) {
  return useAuth().isSignedIn ? <>{children}</> : null
}

export function SignedOut({ children }: { children: ReactNode }) {
  return useAuth().isSignedIn === false ? <>{children}</> : null
}
`,
)

writeFileSync('.audit-tokens.json', JSON.stringify(tokens))
console.log('Wrote convex/auth.config.ts, audit-clerk.tsx and .audit-tokens.json (people a and b, valid for a day).')
