#!/usr/bin/env bash
set -u

root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
ruby -ryaml - "$root" <<'RUBY'
root = ARGV[0]
errors = []
flows = Dir["#{root}/.github/workflows/*.{yml,yaml}"].sort.to_h { |f| [File.basename(f), YAML.load_file(f)] }
triggers = ->(w) { t = w[true]; t.is_a?(Hash) ? t : Array(t).to_h { |k| [k, nil] } }
secret = ->(node) { node.to_s =~ /\$\{\{((?!\}\}).)*\bsecrets\b/im }
on_master = ->(cond) { !cond.include?('||') && cond.split('&&').map(&:strip).include?("github.ref == 'refs/heads/master'") }

flows.each do |name, w|
  on = triggers.(w)
  errors << "#{name}: references tech-scripts" if w.to_s.include?('tech-scripts')
  errors << "#{name}: uses pull_request_target" if on.key?('pull_request_target')
  errors << "#{name}: uses secrets on #{(on.keys - %w[schedule workflow_dispatch push]).join(', ')}" \
    if secret.(w) && (on.keys - %w[schedule workflow_dispatch push]).any?
  errors << "#{name}: uses secrets on a push outside master" \
    if secret.(w) && on.key?('push') && (on['push'] || {})['branches'] != ['master']
  errors << "#{name}: secrets in the workflow env" if secret.(w['env'])
  w['jobs'].each do |id, job|
    errors << "#{name}/#{id}: secrets in the job env" if secret.(job['env'])
    errors << "#{name}/#{id}: uses secrets without a master ref condition" \
      if secret.(job) && !on_master.(job['if'].to_s)
    errors << "#{name}/#{id}: calls a reusable workflow" if job['uses']
    (job['steps'] || []).each do |s|
      label = "#{name}/#{id}/#{s['name'] || s['uses']}"
      errors << "#{label}: action not pinned by SHA" if s['uses'] && s['uses'] !~ /@\h{40}\z/
      errors << "#{label}: expression inside a script" if s['run'].to_s.include?('${{')
      next unless secret.(job) && s['uses'].to_s.start_with?('actions/checkout@')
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
  moving = auto['jobs'].values.flat_map { |j| j['steps'] }.select do |s|
    s['uses'].to_s.start_with?('actions/checkout@') && ![nil, '${{ github.sha }}'].include?(s.dig('with', 'ref'))
  end
  errors << 'auto-release.yml: a checkout follows a branch, not the triggering commit' if moving.any?
else
  errors << 'auto-release.yml is missing'
end

errors.each { |e| puts "FAIL: #{e}" }
exit 1 if errors.any?
puts "OK: #{flows.size} workflows follow the release security rules."
RUBY
