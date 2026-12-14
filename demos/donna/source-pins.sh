# The donna demo's source pin, sourced by config/source-pins.sh: the commit of Donna's repository
# (local, not published) that its build.py makes the archive from, fetched from DONNA_CHECKOUT by
# scripts/fetch-pinned-checkout.sh, whatever that checkout holds. The recipe pins the archive.
DOLLY_DONNA_VERSION=0.0.0
DOLLY_DONNA_URL="${DONNA_CHECKOUT:-${HOME}/dev/donna}"
DOLLY_DONNA_COMMIT=43e738a9624955b360c8ec72e6123058d4c9fc4c
