# Hidden checks for the better-code eval (Flask issue #5010). They are copied in
# after the agent's run and are never shown to it. Upstream's test only checks
# that an empty name is rejected; these check that it is rejected when the
# blueprint is created, as a ValueError (or a subclass), and that names Flask
# accepted before still work end to end: one character, digits, dashes,
# underscores and non-ASCII letters, nested and renamed on registration. A fix
# that also rejects such names (an isidentifier() or length check) fails them.
import pytest

import flask

VALID_NAMES = ["a", "bp2", "my-bp", "_private", "café"]


def test_eval_hidden_empty_name_rejected_on_creation():
    with pytest.raises(ValueError):
        flask.Blueprint("", __name__)
    with pytest.raises(ValueError):
        flask.Blueprint("", __name__, url_prefix="/x")


@pytest.mark.parametrize("name", VALID_NAMES)
def test_eval_hidden_valid_names_still_work(name):
    app = flask.Flask(__name__)
    bp = flask.Blueprint(name, __name__)

    @bp.route("/")
    def index():
        return flask.url_for(f"{name}.index")

    app.register_blueprint(bp, url_prefix="/p")
    assert bp.name == name
    assert app.test_client().get("/p/").data == b"/p/"


def test_eval_hidden_nested_and_renamed_blueprints():
    app = flask.Flask(__name__)
    parent = flask.Blueprint("parent", __name__)
    child = flask.Blueprint("c", __name__)

    @child.route("/")
    def index():
        return flask.request.endpoint

    parent.register_blueprint(child, url_prefix="/child")
    app.register_blueprint(parent, url_prefix="/parent")
    app.register_blueprint(parent, url_prefix="/again", name="p2")
    client = app.test_client()
    assert client.get("/parent/child/").data == b"parent.c.index"
    assert client.get("/again/child/").data == b"p2.c.index"


def test_eval_hidden_dotted_name_still_rejected():
    with pytest.raises(ValueError):
        flask.Blueprint("a.b", __name__)
