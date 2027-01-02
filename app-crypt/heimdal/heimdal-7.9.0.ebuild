# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

inherit autotools db-use flag-o-matic multilib-minimal python-any-r1

DESCRIPTION="Kerberos 5 implementation from KTH"
HOMEPAGE="https://www.heimdal.software/"
SRC_URI="https://github.com/${PN}/${PN}/archive/refs/tags/${P}.tar.gz -> ${P}.gh.tar.gz"
S="${WORKDIR}/${PN}-${P}"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~alpha ~amd64 ~arm ~arm64 ~hppa ~mips ~ppc ~ppc64 ~riscv ~s390 ~sparc ~x86"
IUSE="afs +berkdb caps gdbm hdb-ldap +lmdb otp selinux static-libs test"
RESTRICT="!test? ( test )"

# 717740
REQUIRED_USE="otp? ( berkdb )"

CDEPEND="
	>=dev-db/sqlite-3.8.2[${MULTILIB_USEDEP}]
	>=sys-fs/e2fsprogs-1.46.4-r51[${MULTILIB_USEDEP}]
	sys-libs/ncurses:0=[${MULTILIB_USEDEP}]
	>=sys-libs/readline-6.2_p5-r1:0=[${MULTILIB_USEDEP}]
	virtual/libcrypt:=[${MULTILIB_USEDEP}]
	afs? ( net-fs/openafs )
	berkdb? ( >=sys-libs/db-4.8.30-r1:*[${MULTILIB_USEDEP}] )
	caps? ( sys-libs/libcap-ng )
	gdbm? ( >=sys-libs/gdbm-1.10-r1:=[${MULTILIB_USEDEP}] )
	hdb-ldap? ( >=net-nds/openldap-2.3.0:= )
	lmdb? ( dev-db/lmdb:=[${MULTILIB_USEDEP}] )
	!!app-crypt/mit-krb5
	!!app-crypt/mit-krb5-appl
"

DEPEND="${CDEPEND}"

BDEPEND="
	${PYTHON_DEPS}
	app-alternatives/lex
	app-alternatives/yacc
	dev-lang/perl
	sys-apps/texinfo
	>=sys-fs/e2fsprogs-1.46.4-r51
	virtual/pkgconfig
"

RDEPEND="
	${CDEPEND}
	selinux? ( sec-policy/selinux-kerberos )
"

MULTILIB_WRAPPED_HEADERS=(
	/usr/include/krb5-types.h
	/usr/include/cms_asn1.h
	/usr/include/digest_asn1.h
	/usr/include/hdb_asn1.h
	/usr/include/krb5_asn1.h
	/usr/include/pkcs12_asn1.h
	/usr/include/pkinit_asn1.h
	/usr/include/rfc2459_asn1.h
)

MULTILIB_CHOST_TOOLS=(
	/usr/bin/krb5-config
)

PATCHES=(
	"${FILESDIR}/heimdal_disable-check-iprop.patch"
	"${FILESDIR}/heimdal_tinfo.patch"
	"${FILESDIR}/heimdal_build-headers-before-use.patch"
	"${FILESDIR}/heimdal_fix-db60.patch"
	"${FILESDIR}/heimdal-7.8.0-CVE-2022-45142.patch"
	"${FILESDIR}/heimdal-7.8.0-configure-clang16.patch"
	"${FILESDIR}/heimdal-7.8.0-autoconf-2.72.patch"
	"${FILESDIR}/heimdal-7.9.0-doc-vars-texi.patch"
	"${FILESDIR}/heimdal-7.9.0-gssapi-parallel-build.patch"
	"${FILESDIR}/heimdal-7.9.0-perl-json-pp.patch"
)

src_prepare() {
	default
	eautoreconf
}

src_configure() {
	# QA
	append-flags -fno-strict-aliasing
	# bug #918939
	append-ldflags $(test-flags-CCLD -Wl,--undefined-version)

	multilib-minimal_src_configure
}

multilib_src_configure() {
	local myeconfargs=(
		--enable-kcm
		--disable-osfc2
		--enable-shared
		--with-libintl="${EPREFIX}"/usr
		--with-libintl-lib="${EPREFIX}/usr/$(get_libdir)"
		--with-readline="${EPREFIX}"/usr
		--with-readline-lib="${EPREFIX}/usr/$(get_libdir)"
		--with-sqlite3="${EPREFIX}"/usr
		--with-sqlite3-lib="${EPREFIX}/usr/$(get_libdir)"
		--libexecdir="${EPREFIX}"/usr/sbin
		--enable-pthread-support
		--enable-kx509
		--enable-pk-init
		--with-ipv6
		--without-openssl
		$(use_enable afs afs-support)
		$(use_enable gdbm ndbm-db)
		$(use_enable lmdb mdb-db)
		$(use_enable otp)
		$(use_enable static-libs static)
		$(multilib_native_use_with caps capng)
	)
	if multilib_is_native_abi && use hdb-ldap; then
		myeconfargs+=(
			--with-openldap="${EPREFIX}"/usr
			--with-openldap-lib="${EPREFIX}/usr/$(get_libdir)"
		)
	else
		myeconfargs+=(
			--without-openldap
		)
	fi
	if use berkdb; then
		myeconfargs+=(
			--with-berkeley-db
			--with-berkeley-db-include="$(db_includedir)"
		)
	else
		myeconfargs+=(
			--without-berkeley-db
		)
	fi

	# bug #893742: prevent configure from falling back to CLANG_FORMAT=no
	CONFIG_SHELL="${BROOT}"/bin/bash ECONF_SOURCE="${S}" \
		ac_cv_prog_CLANG_FORMAT=true \
		econf "${myeconfargs[@]}"
}

multilib_src_compile() {
	if multilib_is_native_abi; then
		emake
	else
		emake -C include
		emake -C lib
		emake -C kdc
		emake -C tools
		emake -C tests/plugin
	fi
}

multilib_src_test() {
	multilib_is_native_abi && emake -j1 check
}

multilib_src_install() {
	if multilib_is_native_abi; then
		INSTALL_CATPAGES="no" emake DESTDIR="${D}" install
	else
		emake -C include DESTDIR="${D}" install
		emake -C lib DESTDIR="${D}" install
		emake -C kdc DESTDIR="${D}" install
		emake -C tools DESTDIR="${D}" install
		emake -C tests/plugin DESTDIR="${D}" install
	fi
}

multilib_src_install_all() {
	dodoc ChangeLog* README NEWS TODO

	# client rename
	mv "${ED}"/usr/share/man/man1/{,k}su.1 || die
	mv "${ED}"/usr/bin/{,k}su || die

	newinitd "${FILESDIR}"/heimdal-kdc.initd-r2 heimdal-kdc
	newinitd "${FILESDIR}"/heimdal-kadmind.initd-r2 heimdal-kadmind
	newinitd "${FILESDIR}"/heimdal-kpasswdd.initd-r2 heimdal-kpasswdd
	newinitd "${FILESDIR}"/heimdal-kcm.initd-r1 heimdal-kcm

	newconfd "${FILESDIR}"/heimdal-kdc.confd heimdal-kdc
	newconfd "${FILESDIR}"/heimdal-kadmind.confd heimdal-kadmind
	newconfd "${FILESDIR}"/heimdal-kpasswdd.confd heimdal-kpasswdd
	newconfd "${FILESDIR}"/heimdal-kcm.confd heimdal-kcm

	insinto /etc
	newins "${S}"/krb5.conf krb5.conf.example

	if use hdb-ldap; then
		insinto /etc/openldap/schema
		doins "${S}/lib/hdb/hdb.schema"
	fi

	if ! use static-libs ; then
		find "${ED}" -name "*.la" -delete || die
	fi

	# default database dir
	keepdir /var/heimdal
}

pkg_postinst() {
	local v
	for v in ${REPLACING_VERSIONS}; do
		if ver_test "${v}" -lt 7.9.0; then
			elog "Heimdal 7.9.0 removes the kf/kfd programs and the RANGE: address syntax."
			elog "The fast_7_8_client_compat KDC option defaults to true to preserve older"
			elog "FAST client behavior; disable it after upgrading those clients."
			break
		fi
	done
}
