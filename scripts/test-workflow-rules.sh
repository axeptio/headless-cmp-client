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
    if secret.(job)
      errors << "#{name}/#{id}: must run only on master with the gate on" unless gated.(job['if'].to_s)
      errors << "#{name}/#{id}: job with bot secrets must run on ubuntu-latest" unless job['runs-on'] == 'ubuntu-latest'
      other = job.keys - %w[name needs if runs-on environment outputs steps timeout-minutes env permissions]
      errors << "#{name}/#{id}: job option not allowed with bot secrets: #{other.join(', ')}" if other.any?
      (job['steps'] || []).each do |s|
        other = s.keys - %w[name id if env run uses with]
        errors << "#{name}/#{id}/#{s['name']}: step option not allowed with bot secrets: #{other.join(', ')}" if other.any?
        next unless s['uses'].to_s.start_with?('actions/checkout@')
        other = (s['with'] || {}).keys - %w[ref path fetch-depth persist-credentials]
        errors << "#{name}/#{id}/#{s['name']}: checkout option not allowed with bot secrets: #{other.join(', ')}" if other.any?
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
scripts = '.github/scripts/release/'
{
  'create-release-pr.yml' => [[['develop', nil], [sha, '.automation']], ".automation/#{scripts}", 'must check out develop at the root and github.sha in .automation'],
  'auto-release.yml' => [[[sha, nil]], scripts, 'must check out github.sha only']
}.each do |name, (checkouts, prefix, message)|
  jobs = (flows[name] || { 'jobs' => {} })['jobs'].select { |_, job| secret.(job) }
  errors << "#{name}: no job uses the bot secrets" if jobs.empty?
  jobs.each do |id, job|
    used = job['steps'].select { |s| s['uses'] }
    found = used.select { |s| s['uses'].start_with?('actions/checkout@') }.map { |s| s['with'].values_at('ref', 'path') }
    errors << "#{name}/#{id}: #{message}" if found != checkouts
    other = used.map { |s| s['uses'].split('@').first } - %w[actions/checkout crazy-max/ghaction-import-gpg]
    errors << "#{name}/#{id}: uses an action that is not allowed with bot secrets: #{other.join(', ')}" if other.any?
    job['steps'].each do |s|
      next if s['run'].nil? || s['run'] =~ /\A#{Regexp.escape(prefix)}[a-z-]+\.sh\z/
      errors << "#{name}/#{id}/#{s['name']}: runs code from outside the reviewed scripts"
    end
  end
end

traced = /\bset\s+([^\n;&|]*\s)?(-[a-z]*x|-[a-z]*o\s+xtrace)|\bxtrace\b|\b(ba|z)?sh\s+(-\S+\s+)*-[a-z]*x|\b(GIT_TRACE\w*|GIT_CURL_VERBOSE|GH_DEBUG)\b/
Dir["#{root}/.github/scripts/release/*.sh", "#{root}/.github/workflows/*.{yml,yaml}"].sort.each do |f|
  errors << "#{File.basename(f)}: can print the token in the public logs" if File.read(f) =~ traced
end

errors.each { |e| puts "FAIL: #{e}" }
exit 1 if errors.any?
puts "OK: #{flows.size} workflows follow the release security rules."
RUBY
