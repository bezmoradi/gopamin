#!/bin/sh
set -eu
rules=$(sh "$(dirname "$0")/generate-yaml.sh" "${1:-}" .go-arch-lint.yml)
printf '%s' "$rules" | perl -MJSON::PP -e '
	my $config = decode_json(join "", <STDIN>);
	my ($components, $deps) = ($config->{components} // {}, $config->{deps} // {});
	my %named;
	for my $component (keys %$deps) {
		$named{$_} = 1 for $component, @{ $deps->{$component}{mayDependOn} // [] };
	}
	my $report = {
		version => $config->{version},
		components => [sort keys %$components],
		undeclared => [sort grep { !exists $components->{$_} } keys %named],
	};
	print JSON::PP->new->canonical->encode($report), "\n";
'
