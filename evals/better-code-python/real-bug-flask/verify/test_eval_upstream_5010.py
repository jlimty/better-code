# Upstream's test from the fix for Flask issue #5010 (pull request #5014),
# copied from tests/test_blueprints.py and renamed so it cannot clash with the
# agent's own tests. Copyright 2010 Pallets, BSD-3-Clause License
# (LICENSE-flask in this folder).
import pytest

import flask


def test_empty_name_not_allowed(app, client):
    with pytest.raises(ValueError):
        flask.Blueprint("", __name__)
