# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit toolchain-funcs

DESCRIPTION="Protein secondary structure assignment from atomic coordinates"
HOMEPAGE="https://gitlab.com/pachoramos/stride"
SRC_URI="https://gitlab.com/pachoramos/${PN}/-/archive/${PV}/${P}.tar.bz2"

LICENSE="STRIDE"
SLOT="0"
KEYWORDS="~amd64 ~ppc ~x86"
RESTRICT="mirror bindist"

src_configure() {
	tc-export CC
}

src_install() {
	dobin ${PN}
	einstalldocs
}
