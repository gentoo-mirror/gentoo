# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8
inherit eapi9-ver go-module optfeature systemd

DESCRIPTION="The official GitLab Runner, written in Go"
HOMEPAGE="https://gitlab.com/gitlab-org/gitlab-runner"
SRC_URI="https://gitlab.com/gitlab-org/gitlab-runner/-/archive/v${PV}/${PN}-v${PV}.tar.bz2 -> ${P}.tar.bz2"
SRC_URI+=" https://dev.gentoo.org/~flow/distfiles/${PN}/${P}-deps.tar.xz"

S="${WORKDIR}/${PN}-v${PV}"

LICENSE="MIT"
# Statically linked Go modules; CC-BY-SA-4.0 is for the installed docs
LICENSE+=" Apache-2.0 BSD BSD-2 CC-BY-SA-4.0 ISC MPL-2.0 ZLIB"
SLOT="0"
KEYWORDS="~amd64 ~ppc64 ~riscv"
IUSE="test"
RESTRICT="!test? ( test )"

COMMON_DEPEND="acct-group/gitlab-runner
	acct-user/gitlab-runner"
DEPEND="${COMMON_DEPEND}"
RDEPEND="${COMMON_DEPEND}
	dev-vcs/git"
BDEPEND=">=dev-lang/go-1.26.11:=
	test? ( dev-vcs/git )"

src_compile() {
	# Upstream's Makefile omits debug information and derives the target
	# architecture from uname, so invoke go directly.
	local pkg=gitlab.com/gitlab-org/gitlab-runner
	local ldflags=(
		-X ${pkg}/common.VERSION=${PV}
		-X ${pkg}/common.BRANCH=$(ver_rs 1 - $(ver_cut 1-2))-stable
	)

	local -x CGO_ENABLED=0
	ego build -ldflags "${ldflags[*]} -X ${pkg}/common.NAME=gitlab-runner" \
		-o bin/gitlab-runner .
	ego build -ldflags "${ldflags[*]} -X ${pkg}/common.NAME=gitlab-runner-helper" \
		-o bin/gitlab-runner-helper ./apps/gitlab-runner-helper
}

src_test() {
	local skip=(
		# expect to be run from within a clean git checkout
		TestCacheArchiverAddingUntrackedFiles
		TestCacheArchiverAddingUntrackedUnicodeFiles
		# needs a working DNS resolver
		TestProbeURLCommand/dns_failure_fails
		# as root, re-executes itself as nobody from within ${T}, which is
		# not accessible to that user
		TestLookPath_SkipsFileOwnerCannotExecute
	)
	local skip_re=$(IFS='|'; echo "${skip[*]}")

	local -x CI=0 CGO_ENABLED=0
	ego test -skip "${skip_re}" ./...
}

src_install() {
	dobin bin/gitlab-runner{,-helper}
	DOCS=( docs CHANGELOG.md README.md )
	einstalldocs
	insinto /usr/share/${PN}
	doins config.toml.example

	newconfd "${FILESDIR}/${PN}-19.confd" "${PN}"
	newinitd "${FILESDIR}/${PN}-19.initd" "${PN}"
	systemd_newunit "${FILESDIR}/${PN}-19.service" "${PN}.service"
	keepdir /etc/${PN}
	# Must not be owned by the gitlab-runner user: jobs run as that user, and
	# the runner, which is running as root, reloads its config from here.
	fperms 0700 /etc/${PN}
}

pkg_postinst() {
	if ver_replacing -lt 18.0.0; then
		ewarn "The logs are now redirected to syslog instead of being stored in /var/log/gitlab-runner"
		ewarn
	fi
	if ver_replacing -lt 19.7.0; then
		ewarn "Docker credential helpers referenced by the DOCKER_AUTH_CONFIG variable are"
		ewarn "now ignored unless they are listed in config.toml under"
		ewarn "[runners.allowed_docker_credential_helpers]."
		ewarn
		ewarn "Cache keys are now hashed by default, so expect cache misses after the"
		ewarn "upgrade. Runners sharing a distributed cache should all be upgraded to"
		ewarn ">=19.0. To keep the old behavior, set FF_HASH_CACHE_KEYS = false in"
		ewarn "[runners.feature_flags]."
		ewarn
	fi
	if ver_replacing -lt 18.8.0-r1; then
		# Older versions installed this directory owned by gitlab-runner, and
		# Portage does not change the ownership of existing directories. Only
		# do this once, to respect a later change by the admin.
		local confdir="${EROOT}/etc/gitlab-runner"
		if [[ $(stat -c %u "${confdir}") != 0 ]]; then
			chown -hR root:root "${confdir}" || die
			ewarn "The ownership of ${confdir} was changed to root, so that CI jobs"
			ewarn "can not replace the configuration of the runner. If you run the runner"
			ewarn "itself as an unprivileged user, then you need to grant that user"
			ewarn "access to the directory again."
			ewarn
		fi
	fi
	optfeature "Git LFS support in the shell executor" dev-vcs/git-lfs
	[[ -f ${EROOT}/etc/gitlab-runner/config.toml ]] && return
	elog
	elog "To use the runner, you need to register it with this command:"
	elog "# gitlab-runner register"
	elog "This will also create the configuration file in /etc/gitlab-runner/config.toml"
}
