"""A simple task manager."""

import json
import os

TASKS_FILE = "tasks.json"


def load_tasks():
    if not os.path.exists(TASKS_FILE):
        return []
    with open(TASKS_FILE) as f:
        return json.load(f)


def save_tasks(tasks):
    with open(TASKS_FILE, "w") as f:
        json.dump(tasks, f, indent=2)


def add_task(title):
    tasks = load_tasks()
    task = {"id": len(tasks) + 1, "title": title, "done": False}
    tasks.append(task)
    save_tasks(tasks)
    print(f"Added: [{task['id']}] {title}")


def list_tasks():
    tasks = load_tasks()
    if not tasks:
        print("No tasks yet.")
        return
    for t in tasks:
        status = "x" if t["done"] else " "
        print(f"[{status}] {t['id']}. {t['title']}")


def complete_task(task_id):
    tasks = load_tasks()
    for t in tasks:
        if t["id"] == task_id:
            t["done"] = True
            save_tasks(tasks)
            print(f"Done: {t['title']}")
            return
    print(f"No task with id {task_id}")


def delete_task(task_id):
    tasks = load_tasks()
    before = len(tasks)
    tasks = [t for t in tasks if t["id"] != task_id]
    if len(tasks) == before:
        print(f"No task with id {task_id}")
        return
    save_tasks(tasks)
    print(f"Deleted task {task_id}")


if __name__ == "__main__":
    import sys

    args = sys.argv[1:]

    if not args or args[0] == "list":
        list_tasks()
    elif args[0] == "add" and len(args) > 1:
        add_task(" ".join(args[1:]))
    elif args[0] == "done" and len(args) > 1:
        complete_task(int(args[1]))
    elif args[0] == "delete" and len(args) > 1:
        delete_task(int(args[1]))
    else:
        print("Usage:")
        print("  python tasks.py list")
        print("  python tasks.py add <title>")
        print("  python tasks.py done <id>")
        print("  python tasks.py delete <id>")
