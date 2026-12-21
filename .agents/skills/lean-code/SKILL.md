---
name: lean-code
description: Use when writing or changing code for a feature, bug fix, or requested refactor. Keep the implementation simple, readable, and complete.
---

Write the smallest readable implementation that delivers the full requested behavior. Reuse existing capabilities. Add an abstraction, dependency, or configuration option only when it solves a concrete problem now. Avoid duplicating rules or storing state you can easily derive.

Simplify the code you introduce. Keep the error handling, accessibility, security, and tests the behavior needs. You may refactor nearby code without asking if it directly simplifies the feature. Verify that the refactor preserves expected behavior in all material respects. Skip unrelated cleanup.
