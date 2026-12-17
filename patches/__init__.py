"""All post-translation changes are applied to freshly generated Lua."""

from . import collection, fast_arrays, orb


def apply(directory):
    collection.patch(directory)
    orb.patch(directory)
    fast_arrays.patch(directory)
