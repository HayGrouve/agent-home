#!/usr/bin/env bash
# Tests for the "ask" rules in config/claude/settings.json: production deploys
# and force pushes must always prompt, and everyday commands must not.
#
# This follows the matching rules at code.claude.com/docs/en/permissions
# ("Wildcard patterns"). It does not run Claude Code itself. Claude Code also
# splits compound commands and strips wrappers and VAR=x before it matches, so
# the tables hold single, bare commands.
#
# Shorthands in the rules: "v*c*" is vercel or vc, "c*" after a runner is convex
# or clerk, "np*" is npm or npx, "pnp*" is pnpm or pnpx, "bun*" is bun or bunx.

SETTINGS="$SOURCE_DIR/config/claude/settings.json"

# Reads one command per line and prints "ask" or "-" before each.
decide() { # decide <settings file>
  python3 -c '
import json, re, sys

def matches(rule, command):
    if rule.endswith(":*"):  # the same as a trailing " *"
        rule = rule[:-2] + " *"
    # A trailing " *" also matches the bare command, if it is the only wildcard.
    if rule.endswith(" *") and rule.count("*") == 1 and command == rule[:-2]:
        return True
    return re.fullmatch(".*".join(map(re.escape, rule.split("*"))), command, re.DOTALL) is not None

rules = [r[5:-1] for r in json.load(open(sys.argv[1]))["permissions"]["ask"] if r.startswith("Bash(")]
for command in sys.stdin.read().splitlines():
    print("ask" if any(matches(r, command) for r in rules) else "-", command)
' "$1"
}

assert_decision() { # assert_decision <ask|->, with commands on stdin
  local commands
  commands="$(cat)"
  assert_eq "$(awk -v decision="$1" '{ print decision, $0 }' <<< "$commands")" "$(decide "$SETTINGS" <<< "$commands")" "decisions"
}

# Rows from the table in the documentation, so that decide() itself is tested.
test_matcher_follows_the_documented_examples() {
  local rule text expected
  while IFS='|' read -r rule expected text; do
    printf '{"permissions": {"ask": ["Bash(%s)"]}}' "$rule" > "$TMPDIR/settings.json"
    assert_eq "$expected $text" "$(decide "$TMPDIR/settings.json" <<< "$text")" "rule '$rule'"
  done << 'EOT'
npm run build|ask|npm run build
npm run build|-|npm run build --watch
npm run *|ask|npm run test --watch
npm run *|ask|npm run
npm run *|-|npm install
git log * main|ask|git log --oneline main
git log * main|-|git log main
git * main|ask|git push origin main
git * main|-|git log
* --version|ask|node --version
ls *|ask|ls
ls *|-|lsof
ls*|ask|lsof
ls:*|ask|ls -la
ls:*|-|lsof
* --help *|ask|npm --help x
* --help *|-|npm --help
git:* push|-|git push
EOT
}

test_production_deploys_ask() {
  assert_decision ask << 'EOT'
vercel --prod
vercel --yes --prod
vercel --prod --yes
vercel deploy --prod
vercel deploy --prebuilt --prod --yes
vercel --cwd apps/web deploy --prod
vercel --target production
vercel --target=production
vercel deploy --target production
vercel deploy --yes --target=production
vercel promote my-app-abc123.vercel.app
vercel promote my-app-abc123.vercel.app --yes
vercel --yes promote my-app-abc123.vercel.app
vercel --scope my-team promote my-app-abc123.vercel.app
vercel rollback
vercel --yes rollback
vercel --cwd apps/web rollback
vercel --yes promote
vercel --yes redeploy
vc --prod
vc --yes deploy --prod
vc deploy --target production
vc promote my-app-abc123.vercel.app
vc rollback
vc --yes rollback
vc redeploy my-app-abc123.vercel.app
npx vercel rollback
pnpm dlx vercel rollback
bunx vercel rollback
npx vercel promote
bunx vercel redeploy
pnpm exec vc --prod
yarn vercel --prod
yarn vercel deploy --target=production
yarn dlx vercel rollback
npx vercel deploy --target production
pnpm vercel promote my-app-abc123.vercel.app
pnpm vercel redeploy my-app-abc123.vercel.app
bunx vercel --target=production
yarn vercel promote my-app-abc123.vercel.app
yarn vercel redeploy my-app-abc123.vercel.app
vercel rollback my-app-abc123.vercel.app
vercel --cwd apps/web rollback my-app-abc123.vercel.app
vercel redeploy my-app-abc123.vercel.app
vercel --scope my-team redeploy my-app-abc123.vercel.app
npx vercel --prod
npx --yes vercel@latest deploy --prod
npm exec -- vercel --yes --prod
pnpm vercel --prod
pnpm dlx vercel --yes --prod
pnpm --filter web exec vercel deploy --target production
pnpx vercel --target=production
bunx vercel --prod
bun x vercel@latest --yes --prod
bunx vercel promote my-app-abc123.vercel.app
pnpm dlx vercel rollback my-app-abc123.vercel.app
npx vercel redeploy my-app-abc123.vercel.app
convex deploy
convex deploy --yes
npx convex deploy
npx convex deploy --yes
npx convex deploy --cmd 'pnpm build'
npx --yes convex@latest deploy
npm exec convex deploy
npm exec -- convex deploy --yes
pnpm convex deploy
pnpm convex deploy --yes
pnpm exec convex deploy
pnpm dlx convex deploy
pnpm dlx convex@latest deploy --yes
pnpm --filter backend exec convex deploy
pnpx convex deploy
bunx convex deploy
bun x convex deploy --yes
bun convex deploy
yarn convex deploy
yarn dlx convex deploy --yes
pnpm run deploy
pnpm run deploy:prod
pnpm --filter web run deploy
npm run deploy
npm --prefix web run deploy
bun run deploy
bun deploy
yarn run deploy
yarn deploy
clerk deploy
clerk deploy --domain example.com --yes
clerk --mode agent deploy --domain example.com
npx clerk deploy
pnpm dlx clerk@latest deploy --yes
bunx clerk deploy
EOT
}

test_force_pushes_and_admin_merges_ask() {
  assert_decision ask << 'EOT'
git push --force
git push --force origin main
git push origin main --force
git push -f
git push -f origin main
git push origin main -f
git push -fu origin topic
git push -uf origin topic
git push -vf
git push -vf origin topic
git push -qf origin topic
git push "--force"
git push '--force' origin topic
git push origin topic "-f"
git push origin +main
git push origin +HEAD:main
git push origin "+topic:main"
git push origin '+topic:main'
git push --mirror
git push --force-with-lease --force
git push origin --delete topic
git push -d origin topic
git push origin -d topic
git push origin :topic
git push origin ":topic"
git push origin ':topic'
git -C ../app push --force
git -C ../app push --force origin main
git -C ../app push origin main --force
git -C ../app push -f
git -C ../app push origin main -f
git -C ../app push -uf origin topic
git -C ../app push -vf origin topic
git -C ../app push -qf origin topic
git -C ../app push "--force"
git -C ../app push origin +main
git -C ../app push '--force'
git -C ../app push origin "+main"
git -C ../app push origin '+main'
git -C ../app push origin ':topic'
git -C ../app push -d origin topic
git -C ../app push origin ":topic"
git -C ../app push --mirror
git -C ../app push origin --delete topic
git -C ../app push origin :topic
git -c push.default=current push --force
git --git-dir=../app/.git push -f origin main
git --no-pager -C ../app push --force
gh pr merge --admin
gh pr merge 12 --merge --admin
gh pr merge --admin 12 --squash
gh pr -R owner/repo merge 12 --admin
EOT
}

test_everyday_commands_do_not_ask() {
  assert_decision - << 'EOT'
vercel
vercel --yes
vercel deploy
vercel deploy --prebuilt
vercel deploy --target preview
vercel ls
vercel ls --environment production
vercel inspect my-app-abc123.vercel.app --logs
vercel logs --environment production
vercel env ls production
vercel env pull .env.local --environment=production
vercel link --yes --project my-app
npx convex dev --once
npx convex dev
npx convex run deployments:list
npx convex logs
npx convex env list
npx convex data
pnpm convex dev --once
pnpm dlx convex@latest dev --once
pnpm exec convex codegen
bunx convex dev --once
bun x convex dev --once
npx convex deployment select dev
pnpm install --prod
pnpm add -D vercel convex
pnpm run build
pnpm test tests/deploy.test.ts
pnpm vitest run deploy
npx vitest run deploy
npx vercel deploy
npx vercel deploy --yes
pnpm dlx vercel deploy --target preview
bunx vercel deploy
yarn vercel deploy
yarn install --production
yarn convex dev --once
vc
vc deploy
vc env ls production
clerk doctor
clerk env pull
clerk --mode agent users list
git push
git push -u origin topic
git push origin HEAD:topic
git push --follow-tags
git push --force-with-lease
git push --force-with-lease origin topic
git push origin topic --force-with-lease
git push --force-with-lease=topic:abc123 --force-if-includes origin topic
git push -u origin feat/c++
git push origin "feat/topic"
git push --dry-run origin topic
git push --verbose --force-with-lease
git -C ../app commit -m "Fix push for c++ files"
git -C ../app push
git -C ../app push -u origin topic
git -C ../app push --force-with-lease origin topic
git -C ../app log --oneline -5
git commit -m "Ask before npx convex deploy, vercel --prod and git push --force"
git log --grep "push --force"
git fetch origin
gh pr merge 12 --merge
gh pr create --title "Ask before gh pr merge --admin" --fill
gh pr view 12 --json state
EOT
}

# Safe commands that ask anyway: the wildcards cannot tell them from a dangerous
# one. Move a line to the table above if a rule ever learns the difference.
test_known_needless_questions() {
  assert_decision ask << 'EOT'
pnpm --filter web vitest run deploy
pnpm vitest run convex deploy
pnpm --filter client exec vercel deploy
vercel ls rollback-demo
clerk apps create deploy-demo
git -C ../app commit -m "Never push --force to main"
EOT
}
