# Welcome to Markdown Viewer

This is a **beautiful** markdown renderer for macOS.

## Features

- Clean, Typora-like typography
- Dark mode support (automatic)
- Drag and drop files
- Simple and fast

### Task Lists

- [x] Implement markdown parser
- [x] Add dark mode support
- [ ] Add syntax highlighting
- [ ] Export to PDF

### Nested Lists

- First level item
    - Second level item
    - Another second level
        - Third level deep
        - Still third level
    - Back to second
- Another first level

## Tables

| Phase | Your Time | When |
|-------|-----------|------|
| Pre-work docs | 16 hours | Dec 30 - Jan 3 |
| Week 1 onboarding | 8 hours | Jan 6-10 |
| Week 2 onboarding | 5 hours | Jan 13-17 |
| **Total** | **39 hours** | **8 weeks** |

### Code Examples

Inline code looks like `this`.

```swift
func greet(name: String) -> String {
    // Return a greeting message
    let message = "Hello, \(name)!"
    return message
}

class Person {
    var name: String = "John"
    var age: Int = 30
}
```

```python
def factorial(n):
    # Calculate factorial recursively
    if n <= 1:
        return 1
    return n * factorial(n - 1)

result = factorial(5)
print(f"Result: {result}")
```

```sql
SELECT users.name, orders.total
FROM users
LEFT JOIN orders ON users.id = orders.user_id
WHERE orders.total > 100
ORDER BY orders.total DESC
LIMIT 10;
```

## Formatting

You can use *italic*, **bold**, or ***both***. Also ~~strikethrough~~.

> This is a blockquote. It looks elegant with a subtle left border.

## Links

Visit [Apple](https://apple.com) for more information.

---

That's it! Enjoy your markdown viewing experience.
