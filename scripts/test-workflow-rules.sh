#!/usr/bin/env bash
set -u

root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
ruby -ryaml - "$root" <<'RUBY'
root = ARGV[0]
errors = []
flows = Dir["#{root}/.github/workflows/*.{yml,yaml}"].sort.to_h { |f| [File.basename(f), YAML.load_file(f)] }
triggers = ->(w) { t = w[true]; t.is_a?(Hash) ? t : Array(t).to_h { |k| [k, nil] } }
secret = ->(node) { node.to_s =~ /\$\{\{((?!\}\}).)*\bsecrets\b/im }
terms = ->(cond) { cond.sub(/\A\s*\$\{\{(.*)\}\}\s*\z/m, '\1').split('&&').map(&:strip) }
on_master = ->(cond) { !cond.include?('||') && terms.(cond).include?("github.ref == 'refs/heads/master'") }
gated = lambda do |cond|
  on_master.(cond) && terms.(cond).include?("needs.gate.outputs.enabled == 'true'") &&
    terms.(cond).all? { |t| t =~ /\A(github\.ref|needs\.[a-z-]+\.outputs\.[a-z_]+) == '[a-z\/]+'\z/ }
end
read_only = ->(perms) { perms.is_a?(Hash) && perms.values.all? { |v| %w[read none].include?(v) } }
title_check = { 'pull-requests' => 'write', 'contents' => 'read' }

flows.each do |name, w|
  on = triggers.(w)
  errors << "#{name}: references tech-scripts" if w.to_s.include?('tech-scripts')
  errors << "#{name}: uses pull_request_target" if on.key?('pull_request_target')
  errors << "#{name}: uses secrets on #{(on.keys - %w[schedule workflow_dispatch push]).join(', ')}" \
    if secret.(w) && (on.keys - %w[schedule workflow_dispatch push]).any?
  errors << "#{name}: uses secrets on a push outside master" \
    if secret.(w) && on.key?('push') && (on['push'] || {})['branches'] != ['master']
  errors << "#{name}: secrets in the workflow env" if secret.(w['env'])
  errors << "#{name}: sets workflow defaults" if w.key?('defaults')
  errors << "#{name}: has no read-only permissions" \
    unless read_only.(w['permissions']) || (name == 'validate-pull-request-title.yml' && w['permissions'] == title_check)
  w['jobs'].each do |id, job|
    errors << "#{name}/#{id}: raises the job permissions" if job.key?('permissions') && !read_only.(job['permissions'])
    if secret.(job) || (id == 'build' && %w[auto-release.yml create-release-pr.yml].include?(name))
      errors << "#{name}/#{id}: must run only on master with the gate on" unless gated.(job['if'].to_s)
      errors << "#{name}/#{id}: release job must run on ubuntu-24.04" unless job['runs-on'] == 'ubuntu-24.04'
      other = job.keys - %w[name needs if runs-on environment outputs steps timeout-minutes env permissions]
      errors << "#{name}/#{id}: job option not allowed in a release job: #{other.join(', ')}" if other.any?
      (job['steps'] || []).each do |s|
        other = s.keys - %w[name id if env run uses with]
        errors << "#{name}/#{id}/#{s['name']}: step option not allowed in a release job: #{other.join(', ')}" if other.any?
        next unless s['uses'].to_s.start_with?('actions/checkout@')
        other = (s['with'] || {}).keys - %w[ref path fetch-depth persist-credentials]
        errors << "#{name}/#{id}/#{s['name']}: checkout option not allowed in a release job: #{other.join(', ')}" if other.any?
      end
    end
    errors << "#{name}/#{id}: secrets in the job env" if secret.(job['env'])
    errors << "#{name}/#{id}: uses secrets without a master ref condition" \
      if secret.(job) && !on_master.(job['if'].to_s)
    environment = job['environment'].is_a?(Hash) ? job['environment']['name'] : job['environment']
    errors << "#{name}/#{id}: uses secrets outside the release environment" if secret.(job) && environment != 'release'
    errors << "#{name}/#{id}: calls a reusable workflow" if job['uses']
    (job['steps'] || []).each do |s|
      label = "#{name}/#{id}/#{s['name'] || s['uses']}"
      errors << "#{label}: action not pinned by SHA" if s['uses'] && s['uses'] !~ /@\h{40}\z/
      errors << "#{label}: expression inside a script" if s['run'].to_s.include?('${{')
      next unless s['uses'].to_s.start_with?('actions/checkout@')
      errors << "#{label}: checkout keeps credentials" unless s.dig('with', 'persist-credentials') == false
    end
  end
end

release = flows['create-release-pr.yml']
auto = flows['auto-release.yml']
if release
  on = triggers.(release)
  errors << 'create-release-pr.yml: no weekly schedule' unless on['schedule'] == [{ 'cron' => '0 8 * * 1' }]
  errors << 'create-release-pr.yml: no manual dispatch' unless on.key?('workflow_dispatch')
else
  errors << 'create-release-pr.yml is missing'
end
if auto
  errors << 'auto-release.yml: does not run on a push to master' unless triggers.(auto).dig('push', 'branches') == ['master']
  moving = auto['jobs'].values.flat_map { |j| j['steps'] || [] }.select do |s|
    s['uses'].to_s.start_with?('actions/checkout@') && ![nil, '${{ github.sha }}'].include?(s.dig('with', 'ref'))
  end
  errors << 'auto-release.yml: a checkout follows a branch, not the triggering commit' if moving.any?
else
  errors << 'auto-release.yml is missing'
end

sha = '${{ github.sha }}'
token = '${{ steps.token.outputs.token }}'
artifact_dir = '${{ runner.temp }}/release'
app = 'actions/create-github-app-token'
reviewed = '.github/scripts/release/'
actions = {
  'gate' => %w[actions/checkout],
  'build' => %w[actions/checkout actions/upload-artifact],
  'publish' => ['actions/checkout', app, 'actions/download-artifact']
}
credentials = {
  'import-key' => { 'GPG_PRIVATE_KEY' => '${{ secrets.RELEASE_GPG_PRIVATE_KEY }}' },
  'create-tag' => { 'GIT_AUTH_TOKEN' => token },
  'publish-release' => { 'GH_TOKEN' => token },
  'sync-back' => { 'GH_TOKEN' => token, 'GIT_AUTH_TOKEN' => token },
  'publish-pr' => { 'GH_TOKEN' => token, 'GIT_AUTH_TOKEN' => token }
}
app_options = {
  'client-id' => '${{ vars.RELEASE_APP_CLIENT_ID }}',
  'private-key' => '${{ secrets.RELEASE_APP_PRIVATE_KEY }}',
  'repositories' => 'headless-cmp-client',
  'permission-contents' => 'write',
  'permission-pull-requests' => 'write'
}
people = /\A[\w-]+(,[\w-]+)*\z/
variables = {
  'SOURCE_BRANCH' => 'develop',
  'TARGET_BRANCH' => 'master',
  'GNUPGHOME' => '/dev/shm/release-gnupg',
  'ARTIFACT_DIR' => artifact_dir,
  'NOTES_FILE' => "#{artifact_dir}/notes.md",
  'VERSION' => '${{ steps.artifact.outputs.version }}',
  'BRANCH_NAME' => '${{ steps.branch.outputs.branch_name }}',
  'GPG_PRIVATE_KEY' => '${{ secrets.RELEASE_GPG_PRIVATE_KEY }}',
  'BOT_EMAIL' => '${{ vars.RELEASE_BOT_EMAIL }}',
  'GIT_AUTH_TOKEN' => token,
  'GH_TOKEN' => token,
  'ASSIGNEES' => people,
  'REVIEWERS' => people
}
credential = /\bsecrets\b|steps\.token\b|github\.token\b/
{
  'create-release-pr.yml' => [
    [['develop', nil], [sha, '.automation']], ".automation/#{reviewed}",
    'must check out develop at the root and github.sha in .automation',
    %w[load-artifact check-source create-branch apply-changelog bump-version import-key git-auth publish-pr remove-key]
  ],
  'auto-release.yml' => [
    [[sha, nil]], reviewed, 'must check out github.sha only',
    %w[load-artifact check-release import-key git-auth create-tag publish-release sync-back remove-key]
  ]
}.each do |name, (checkouts, prefix, message, sequence)|
  jobs = (flows[name] || { 'jobs' => {} })['jobs']
  errors << "#{name}: no job uses the bot secrets" if jobs.none? { |_, job| secret.(job) }
  errors << "#{name}: jobs must be gate, build and publish" if jobs.keys != %w[gate build publish]
  jobs.each do |id, job|
    label = "#{name}/#{id}"
    steps = job['steps'] || []
    used = steps.select { |s| s['uses'] }
    names = used.map { |s| s['uses'].split('@').first }
    errors << "#{label}: must use only #{(actions[id] || []).join(', ')}" if names.uniq.sort != (actions[id] || []).sort
    if id != 'publish' && job.to_s =~ /\b(secrets|vars|environment)\b|token/i
      errors << "#{label}: only publish may read a secret, a variable or a token"
    end
    next if id == 'gate'
    found = used.select { |s| s['uses'].start_with?('actions/checkout@') }.map { |s| (s['with'] || {}).values_at('ref', 'path') }
    errors << "#{label}: #{message}" if found != checkouts
    steps.each do |s|
      next if s['run'].nil? || s['run'] =~ /\A#{Regexp.escape(prefix)}[a-z-]+\.sh\z/
      errors << "#{label}/#{s['name']}: runs code from outside the reviewed scripts"
    end
  end
  next unless (publish = jobs['publish'])

  label = "#{name}/publish"
  steps = publish['steps']
  scopes = { 'workflow' => flows[name]['env'], 'job' => publish['env'] }.to_a + steps.map { |s| [s['name'], s['env']] }
  scopes.each do |scope, env|
    bad = (env || {}).reject { |k, v| variables.key?(k) && variables[k] === v.to_s }.keys
    errors << "#{label}/#{scope}: variable not allowed: #{bad.join(', ')}" if bad.any?
  end
  script = ->(s) { s['run'].to_s[%r{([a-z-]+)\.sh\z}, 1] }
  errors << "#{label}: scripts must run in the reviewed order" if steps.map(&script).compact != sequence
  known = publish.to_s.scan(/\bsecrets\b[^ ,}]*/).uniq - %w[secrets.RELEASE_APP_PRIVATE_KEY secrets.RELEASE_GPG_PRIVATE_KEY]
  errors << "#{label}: reads another secret: #{known.join(', ')}" if known.any?
  minted = steps.select { |s| s['uses'].to_s.start_with?("#{app}@") }
  unless minted.size == 1 && minted[0]['id'] == 'token' && minted[0]['with'] == app_options
    errors << "#{label}: the token must cover this repository only, with contents and pull-requests write"
  end
  (steps - minted).each do |s|
    held = (s['env'] || {}).select { |_, v| v.to_s =~ credential }
    allowed = credentials[script.(s)] || {}
    errors << "#{label}/#{s['name']}: has a credential it does not need, or misses one" if held != allowed
    errors << "#{label}/#{s['name']}: gives a credential to an action" if s['with'].to_s =~ credential
  end
  fetched = steps.select { |s| s['uses'].to_s.start_with?('actions/download-artifact@') }.map { |s| s['with'] }
  loaded = steps.select { |s| script.(s) == 'load-artifact' }.map { |s| s['env'] }
  errors << "#{label}: must validate the artifact it downloads" \
    unless fetched == [{ 'name' => 'release', 'path' => artifact_dir }] && loaded == [{ 'ARTIFACT_DIR' => artifact_dir }]
  errors << "#{label}: uses a build output without validation" if steps.to_s.include?('needs.')
  versions = steps.map { |s| (s['env'] || {})['VERSION'] }.compact.uniq
  errors << "#{label}: the version must come from the validated artifact" if versions != ['${{ steps.artifact.outputs.version }}']
  errors << "#{label}: the signing key must stay in memory" if (publish['env'] || {})['GNUPGHOME'] != '/dev/shm/release-gnupg'
  errors << "#{label}: the signing key must always be removed last" \
    unless script.(steps.last) == 'remove-key' && steps.last['if'] == 'always()'
  errors << "#{label}: a step before the last one is conditional" if steps[0..-2].any? { |s| s.key?('if') }
end

traced = /\bset\s+([^\n;&|]*\s)?(-[a-z]*x|-[a-z]*o\s+xtrace)|\bxtrace\b|\b(ba|z)?sh\s+(-\S+\s+)*-[a-z]*x|\b(GIT_TRACE\w*|GIT_CURL_VERBOSE|GH_DEBUG)\b/
Dir["#{root}/.github/scripts/release/*.sh", "#{root}/.github/workflows/*.{yml,yaml}"].sort.each do |f|
  errors << "#{File.basename(f)}: can print the token in the public logs" if File.read(f) =~ traced
end

errors.each { |e| puts "FAIL: #{e}" }
exit 1 if errors.any?
puts "OK: #{flows.size} workflows follow the release security rules."
RUBY
