# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

TS_BINDINGS=( python )
PYTHON_COMPAT=( python3_{12..15} )
DISTUTILS_EXT=1
DISTUTILS_OPTIONAL=1
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 tree-sitter-grammar

commitId=0038280b774b65c1b89ba7fec50624d8baed9fe1
DESCRIPTION="Elixir grammar for tree-sitter"
HOMEPAGE="https://elixir-lang.github.io/tree-sitter-elixir"
SRC_URI="https://github.com/elixir-lang/${PN}/archive/refs/tags/v${PV}.tar.gz
	-> ${P}.tar.gz"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64"

src_prepare() {
	sed -e 's/@UPPER_PARSERNAME@/ELIXIR/g' \
		-e 's/@PARSERNAME@/elixir/g' \
		bindings/c/tree-sitter.h.in > bindings/c/tree-sitter-elixir.h \
		|| die
	tree-sitter-grammar_src_prepare
}

src_test() {
	tree-sitter-grammar_src_test

	use python && distutils-r1_src_test
}

python_test() {
	epytest bindings/python/tests
}
