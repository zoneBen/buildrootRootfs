# Default Qt 5 platform plugin for images built without X11/Wayland.
# Only exported when Qt is actually present, so the same overlay can be
# used for non-Qt builds.
if [ -z "${QT_QPA_PLATFORM:-}" ] && \
   { [ -e /usr/lib/libQt5Core.so.5 ] || [ -e /usr/lib/libQt5Core.so ]; }; then
	export QT_QPA_PLATFORM=linuxfb
fi
