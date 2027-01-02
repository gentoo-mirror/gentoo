# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

inherit autotools db-use flag-o-matic multilib-minimal python-any-r1

MY_P="${PN}-$(ver_cut 1-2)"
DESCRIPTION="Kerberos 5 implementation from KTH"
HOMEPAGE="https://www.heimdal.software/"
SRC_URI="https://github.com/${PN}/${PN}/archive/refs/tags/${MY_P}.tar.gz -> ${P}.gh.tar.gz"
S="${WORKDIR}/${PN}-${MY_P}"

# GPL-2 for OpenRC init scripts (bug #425892)
LICENSE="BSD GPL-2"
SLOT="0/8"
KEYWORDS="~alpha ~amd64 ~arm ~arm64 ~hppa ~mips ~ppc ~ppc64 ~riscv ~s390 ~sparc ~x86"
IUSE="berkdb caps gdbm hdb-ldap http +keyutils +lmdb selinux static-libs test"
RESTRICT="!test? ( test )"

CDEPEND="
	>=dev-db/sqlite-3.8.2[${MULTILIB_USEDEP}]
	>=dev-libs/openssl-3.0.0:0=[${MULTILIB_USEDEP}]
	>=sys-fs/e2fsprogs-1.46.4-r51[${MULTILIB_USEDEP}]
	sys-libs/ncurses:0=[${MULTILIB_USEDEP}]
	>=sys-libs/readline-6.2_p5-r1:0=[${MULTILIB_USEDEP}]
	virtual/libcrypt:=[${MULTILIB_USEDEP}]
	berkdb? ( >=sys-libs/db-4.8.30-r1:*[${MULTILIB_USEDEP}] )
	caps? ( sys-libs/libcap-ng )
	gdbm? ( >=sys-libs/gdbm-1.10-r1:=[${MULTILIB_USEDEP}] )
	hdb-ldap? ( >=net-nds/openldap-2.3.0:= )
	http? ( >=net-libs/libmicrohttpd-0.9.37:= )
	keyutils? ( >=sys-apps/keyutils-1.5.8:=[${MULTILIB_USEDEP}] )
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
	"${FILESDIR}/heimdal_fix-db60.patch"
	"${FILESDIR}/heimdal-8.0.0-remove-stale-pc-refs.patch"
	"${FILESDIR}/heimdal-8.0.0-respect-heim-ipc-dir.patch"
	"${FILESDIR}/heimdal-8.0.0-openldap-ber-bvnull.patch"
	"${FILESDIR}/heimdal-8.0.0-fix-test-concurrency-deadlock.patch"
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
		--with-openssl
		--with-readline="${EPREFIX}"/usr
		--with-readline-lib="${EPREFIX}/usr/$(get_libdir)"
		--with-sqlite3="${EPREFIX}"/usr
		--with-sqlite3-lib="${EPREFIX}/usr/$(get_libdir)"
		--libexecdir="${EPREFIX}"/usr/sbin
		--enable-pthread-support
		--enable-kx509
		--enable-pk-init
		--with-ipv6
		$(use_enable gdbm ndbm-db)
		$(use_enable lmdb mdb-db)
		$(use_enable static-libs static)
		$(multilib_native_use_with caps capng)
		$(multilib_native_use_with http microhttpd)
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
	if ! use keyutils; then
		myeconfargs+=(
			ac_cv_header_keyutils_h=no
			ac_cv_funclib_add_key=no
			ac_cv_func_keyctl_get_persistent=no
		)
	fi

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
	if multilib_is_native_abi; then
		# Keep Unix domain socket paths under the path limit.
		local ipc_dir
		ipc_dir=$(mktemp -d /tmp/heimdal-ipc.XXXXXX) || die
		sed -i "s|signal_socket = .*/\(signal[^[:space:]]*\)|signal_socket = ${ipc_dir}/\1|" \
			tests/kdc/krb5*.conf || die
		HEIM_IPC_DIR="${ipc_dir}" nonfatal emake -j1 check
		local ret=$?
		rm -rf "${ipc_dir}"
		[[ ${ret} -eq 0 ]] || die "emake check failed"
	fi
}

multilib_src_install() {
	# bug #912713: keep libexec_heimdaldir out of /usr/sbin/heimdal
	local emakeargs=(
		DESTDIR="${D}"
		libexec_heimdaldir="${EPREFIX}/usr/libexec/heimdal"
	)
	if multilib_is_native_abi; then
		INSTALL_CATPAGES="no" emake "${emakeargs[@]}" install
	else
		emake -C include "${emakeargs[@]}" install
		emake -C lib "${emakeargs[@]}" install
		emake -C kdc "${emakeargs[@]}" install
		emake -C tools "${emakeargs[@]}" install
		emake -C tests/plugin "${emakeargs[@]}" install
	fi
}

multilib_src_install_all() {
	dodoc ChangeLog* README README.md NEWS TODO

	docinto examples
	dodoc kdc/*.example kadmin/*.example kpasswd/*.example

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
		if ver_test "${v}" -lt 8.0.0; then
			ewarn "Heimdal 8.0.0 introduces breaking changes from Heimdal 7.x:"
			ewarn "- NTLM, OTP, AFS (libkafs), libhcrypto, and Heimdal's su have been removed."
			ewarn "- Stronger cryptographic defaults apply (RSA >= 3072 bits, no SHA-1 certs,"
			ewarn "  3DES/RC4 dropped from default keys, fast_7_8_client_compat defaults to false)."
			ewarn "- HDB max-life/max-renew changed to signed 32-bit ints; kx509 config keys changed."
			ewarn "Please review /usr/share/doc/${PF}/NEWS* before upgrading production realms."
			break
		fi
	done

	if ! use berkdb && compgen -G "${EROOT}/var/heimdal/*.db" > /dev/null; then
		ewarn "Berkeley DB HDB files (*.db) were found in ${EROOT}/var/heimdal, but"
		ewarn "USE=berkdb is disabled (no longer enabled by default in Heimdal 8.0)."
		ewarn "Either re-enable USE=berkdb, or enable it temporarily and migrate to LMDB:"
		ewarn "  kadmin -l -H db3:/var/heimdal/heimdal dump /root/heimdal.dump"
		ewarn "  kadmin -l -H lmdb:/var/heimdal/heimdal load /root/heimdal.dump"
	fi
}
