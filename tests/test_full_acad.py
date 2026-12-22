"""The managed job launcher accepts full AutoCAD (acad.exe). Not part of upstream."""

from contextlib import contextmanager

import pytest


@pytest.mark.parametrize("name", ["acad.exe", "acadlt.exe", "ACAD.EXE"])
def test_job_launch_accepts_autocad_and_autocad_lt(tmp_path, monkeypatch, name):
    import autocad_mcp.native_job as module

    exe = tmp_path / name
    exe.touch()
    reached = []

    @contextmanager
    def busy(path):
        reached.append(path)
        raise RuntimeError("DRAWING_BUSY_OR_READ_ONLY")
        yield

    monkeypatch.setattr(module, "exclusive_read_check", busy)
    monkeypatch.setattr(
        module, "start_independent_process", lambda *a, **k: pytest.fail("must not launch")
    )
    with pytest.raises(RuntimeError, match="BUSY"):
        module.launch("C:/work/busy.dwg", tmp_path / "job", exe)
    assert reached, "executable check must pass and move on to the drawing check"
    assert not (tmp_path / "job").exists()


@pytest.mark.parametrize(
    "name", ["notepad.exe", "accoreconsole.exe", "acad.com", "acadlt.exe.bak", "xacad.exe"]
)
def test_job_launch_still_rejects_other_executables(tmp_path, name):
    import autocad_mcp.native_job as module

    exe = tmp_path / name
    exe.touch()
    with pytest.raises(ValueError, match="EXECUTABLE_REQUIRED"):
        module.launch("C:/work/a.dwg", tmp_path / "job", exe)
    assert not (tmp_path / "job").exists()
