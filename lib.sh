#!/bin/sh

# lib.sh
#
# Several utils for knapp-manager scripts and knapp-packages build.sh
#
# Copyright (C) 2026 Miguel Barbosa (hltloop)
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses/>.

# knapp-manager

check_root() # {{{
{
	if [ "$(id -u)" -ne 0 ]; then
		printf 'knapp-packages: ERROR: this command must be ran with root privileges\n'
		exit 1
	fi
} # }}}

# knapp-packages

set_package_vars()
{
	: "${PACKAGE_NAME:?set_package_vars: info.sh not sourced}"
	BUILD_LOGS="/var/cache/knapp/installed/$PACKAGE_NAME"
	TARGET="${PACKAGE_NAME##*/}"
}

reset_logs()
{
	: > "$BUILD_LOGS/build_attributes"
	: > "$BUILD_LOGS/date"
}

fetch_sources()
{
	for link in $SOURCES; do
		if curl -fL -o "$TARGET.tarball" "$link"; then
			printf 'fetch_sources: successfully download %s\n' "$TARGET"
			exit 0
		else
			printf 'fetch_sources: download failed, trying next mirror\n'
		fi
	done

	printf 'fetch_sources: ERROR: all mirrors failed\n'
	exit 1
}

prepare_build()
{
	mkdir -p "$TARGET"
	tar -xvf "$TARGET.tarball" --strip-components=1 -C "$TARGET"
}

strip_package()
{
	: "${DESTDIR:?strip_package: DESTDIR not set}"

	find "$DESTDIR" -type f | while IFS= read -r file; do
		case "$file" in
			*.a|*.o|*.ko)
				strip --strip-debug "$file"
				;;
			*)
				if readelf -h "$file" >/dev/null 2>&1; then
					strip --strip-unneeded "$file"
				fi
				;;
		esac || printf "strip_package: ERROR: failed to strip '%s'\n" "$file" >&2
	done
}

run_install()
{
	if [ -d "$TARGET/build/meson-private" ]; then
		DESTDIR="$DESTDIR" meson install -C "$TARGET/build" --no-rebuild
	elif [ -f "$TARGET/build/build.ninja" ]; then
		DESTDIR="$DESTDIR" ninja -C "$TARGET/build" install
	elif [ -f "$TARGET/build/CMakeCache.txt" ]; then
		DESTDIR="$DESTDIR" make -C "$TARGET/build" install
	elif [ -f "$TARGET/Makefile" ]; then
		DESTDIR="$DESTDIR" make -C "$TARGET" install
	else
		printf "run_install: ERROR: no supported build system found in '%s'\n" "$TARGET" >&2
		return 1
	fi
}

install_package()
{
	: "${DESTDIR:?install_package: DESTDIR not set}"

	if ! run_install; then
		printf "install_package: ERROR: failed to install '%s'\n" "$PACKAGE_NAME"
		reset_logs
		exit 1
	fi

	strip_package
}
