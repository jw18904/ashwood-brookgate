"""Tests for the task manager."""

import json
import os
import pytest
import tasks


@pytest.fixture(autouse=True)
def temp_tasks_file(tmp_path, monkeypatch):
    """Point TASKS_FILE at a temporary file for each test."""
    monkeypatch.setattr(tasks, "TASKS_FILE", str(tmp_path / "tasks.json"))


def test_empty_list_returns_no_tasks():
    assert tasks.load_tasks() == []


def test_add_task():
    tasks.add_task("Buy milk")
    loaded = tasks.load_tasks()
    assert len(loaded) == 1
    assert loaded[0]["title"] == "Buy milk"
    assert loaded[0]["done"] is False


def test_add_multiple_tasks():
    tasks.add_task("First")
    tasks.add_task("Second")
    loaded = tasks.load_tasks()
    assert len(loaded) == 2
    assert loaded[1]["id"] == 2


def test_complete_task():
    tasks.add_task("Walk the dog")
    tasks.complete_task(1)
    loaded = tasks.load_tasks()
    assert loaded[0]["done"] is True


def test_complete_nonexistent_task(capsys):
    tasks.complete_task(99)
    assert "No task with id 99" in capsys.readouterr().out


def test_delete_task():
    tasks.add_task("Temporary")
    tasks.delete_task(1)
    assert tasks.load_tasks() == []


def test_delete_nonexistent_task(capsys):
    tasks.delete_task(42)
    assert "No task with id 42" in capsys.readouterr().out
