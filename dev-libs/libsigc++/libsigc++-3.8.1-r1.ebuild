# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit gnome.org flag-o-matic meson-multilib

DESCRIPTION="Typesafe callback system for standard C++"
HOMEPAGE="https://libsigcplusplus.github.io/libsigcplusplus/
	https://github.com/libsigcplusplus/libsigcplusplus"
SRC_URI="https://github.com/libsigcplusplus/libsigcplusplus/releases/download/${PV}/${P}.tar.xz"

LICENSE="LGPL-2.1+"
SLOT="3"
KEYWORDS="~alpha ~amd64 ~arm ~arm64 ~hppa ~loong ~mips ~ppc ~ppc64 ~riscv ~s390 ~sparc ~x86 ~x64-macos ~x64-solaris"
IUSE="gtk-doc test"
RESTRICT="!test? ( test )"

BDEPEND="
	gtk-doc? (
		app-text/doxygen[dot]
		dev-lang/perl
		dev-libs/libxslt
	)
"

src_prepare() {
	default

	# Install docs under gtk-doc/html to avoid Portage QA warning on
	# /usr/share/doc/libsigc++-3.0 and prevent docompress from compressing
	# the Doxygen tag file, while keeping pkg-config and devhelp consistent.
	sed -i \
		-e 's:docdir=${datadir}/doc/lib:docdir=${datadir}/gtk-doc/html/lib:' \
		sigc++/meson.build || die
	sed -i \
		-e "s:install_datadir / 'doc' / book_name:install_datadir / 'gtk-doc' / 'html' / book_name:" \
		docs/docs/reference/meson.build docs/docs/manual/meson.build || die
}

multilib_src_configure() {
	filter-flags -fno-exceptions #84263

	local emesonargs=(
		-Dbuild-examples=false
		$(meson_native_use_bool gtk-doc build-documentation)
		$(meson_use test build-tests)
	)
	meson_src_configure
}
