# Maintainer: Break Developers
#
# Build and install break straight from this repository:
#
#   makepkg -si          # or, with the project's own tool: breakc -si
#
# When break is not installed yet (bootstrapping), let the host pacman answer
# dependency queries and build the package with breakc:
#
#   PACMAN=pacman breakc -si
#
# makepkg normally stages sources in "$startdir/src", but this project keeps
# its real sources in ./src. To keep that tree intact (also when running
# `makepkg -C`), the block below redirects the build to ./.break-build. Set
# BUILDDIR in the environment to use another location instead.
#
# For a fully static, musl-linked rescue binary that runs without any shared
# libraries, run ./build-static.sh.
#
# TODO: replace USER in `url` with the account that publishes this repository.
#
# To build from a published release tarball instead of the working tree,
# replace `source=()` below with the archive and add its checksum:
#
#   source=("$pkgname-$pkgver.tar.gz::https://github.com/USER/$pkgname/archive/v$pkgver.tar.gz")
#   sha256sums=('...')

pkgname=break
pkgver=7.1.0
pkgrel=1
pkgdesc="Break, a pacman-based package manager with a circular package view"
arch=('x86_64' 'aarch64' 'armv7h')
url="https://github.com/Base-Linux/break"
license=('GPL-2.0-or-later')
depends=(
  bash
  coreutils
  curl
  file
  gawk
  gettext
  glibc
  gnupg
  gpgme
  grep
  libarchive
  libseccomp
  openssl
  sed
)
makedepends=(
  asciidoc
  meson
  ninja
)
checkdepends=(
  fakechroot
  python
)
optdepends=(
  'base-devel: required to use breakc'
  'perl-locale-gettext: translation support in breakc templates'
)
provides=('pacman' 'libalpm.so')
conflicts=('pacman')
replaces=('pacman')
backup=(
  etc/break.conf
  etc/makepkg.conf
  etc/makepkg.conf.d/fortran.conf
  etc/makepkg.conf.d/rust.conf
)

# Keep makepkg from staging in this repository's real ./src directory. This
# also protects the tree from `makepkg -C`. An explicit BUILDDIR wins.
if [[ -n ${startdir:-} && ${BUILDDIR:-} == "$startdir" ]]; then
	BUILDDIR="$startdir/.break-build"
fi

# The source is the working tree this PKGBUILD lives in. This keeps local and
# development builds working without a release tarball or remote repository,
# and includes uncommitted changes.
source=()
sha256sums=()

prepare() {
	local src="$srcdir/$pkgname-$pkgver"

	rm -rf "$src"
	mkdir -p "$src"

	# Copy the working tree, excluding build products, VCS metadata and
	# makepkg's own staging directory.
	tar -C "$startdir" \
		--exclude='./.git' \
		--exclude='./.break-build' \
		--exclude='./build' \
		--exclude='./pkg' \
		--exclude='./break-static' \
		--exclude='./.SRCINFO' \
		--exclude='*/__pycache__' \
		--exclude='*.pyc' \
		--exclude='*.pkg.tar*' \
		--exclude='*.src.tar*' \
		-cf - . | tar -C "$src" -xf -
}

build() {
	cd "$srcdir/$pkgname-$pkgver"

	meson setup build \
		--prefix=/usr \
		--buildtype=plain \
		-Ddoc=auto \
		-Dscriptlet-shell=/usr/bin/bash \
		-Dldconfig=/usr/bin/ldconfig

	meson compile -C build
}

check() {
	cd "$srcdir/$pkgname-$pkgver"
	meson test -C build
}

package() {
	cd "$srcdir/$pkgname-$pkgver"

	DESTDIR="$pkgdir" meson install -C build

	# Break's only configuration file is /etc/break.conf. The old pacman
	# configuration file must never be shipped, not even as a compatibility
	# symlink or leftover file.
	if [[ ! -f "$pkgdir/etc/break.conf" ]]; then
		error "missing /etc/break.conf in package"
		return 1
	fi
}
