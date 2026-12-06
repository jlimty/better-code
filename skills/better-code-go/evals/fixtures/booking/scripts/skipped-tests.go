//go:build ignore

// skipped-tests drops tests that are skipped unconditionally from the output of
// `go test -list`, so the rules gate does not count them as covering a rule.
// A test is dropped when its first statement is t.Skip(...), t.Skipf(...) or
// t.SkipNow() on its own *testing.T (or f on a *testing.F). Skips behind a
// condition, or after other statements, still count.
//
// Run it in the module root, with the listing on stdin:
//
//	go test -list '.*' ./... | go run scripts/skipped-tests.go
//
// It prints the kept names, one per line, in listing order.
package main

import (
	"bufio"
	"fmt"
	"go/ast"
	"go/parser"
	"go/token"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
)

var (
	nameLine = regexp.MustCompile(`^(Test|Fuzz|Example)\w*$`)
	okLine   = regexp.MustCompile(`^ok\s+(\S+)\s`)
)

func fail(format string, args ...any) {
	fmt.Fprintf(os.Stderr, "skipped-tests: "+format+"\n", args...)
	os.Exit(1)
}

func main() {
	module := modulePath("go.mod")
	out := bufio.NewWriter(os.Stdout)
	defer out.Flush()

	var pending []string
	scanner := bufio.NewScanner(os.Stdin)
	for scanner.Scan() {
		line := scanner.Text()
		if nameLine.MatchString(line) {
			pending = append(pending, line)
			continue
		}
		m := okLine.FindStringSubmatch(line)
		if m == nil {
			continue
		}
		skipped := skippedIn(packageDir(module, m[1]))
		for _, name := range pending {
			if !skipped[name] {
				fmt.Fprintln(out, name)
			}
		}
		pending = nil
	}
	if err := scanner.Err(); err != nil {
		fail("reading stdin: %v", err)
	}
	if len(pending) > 0 {
		fail("%d test names after the last ok line, from no package", len(pending))
	}
}

// modulePath returns the module path declared in the go.mod file at path.
func modulePath(path string) string {
	data, err := os.ReadFile(path)
	if err != nil {
		fail("%v", err)
	}
	for _, line := range strings.Split(string(data), "\n") {
		fields := strings.Fields(line)
		if len(fields) < 2 || fields[0] != "module" {
			continue
		}
		if unquoted, err := strconv.Unquote(fields[1]); err == nil {
			return unquoted
		}
		return fields[1]
	}
	fail("no module line in %s", path)
	return ""
}

// packageDir maps an import path to its directory under the module root.
func packageDir(module, importPath string) string {
	if importPath == module {
		return "."
	}
	if rest, ok := strings.CutPrefix(importPath, module+"/"); ok {
		return "./" + rest
	}
	fail("package %s is outside module %s", importPath, module)
	return ""
}

// skippedIn returns the names of the tests in dir that skip unconditionally.
// It parses every *_test.go file there, whatever its build tags or package. A
// name counts only when every definition of it skips: a stub under another
// build tag must not hide the real test.
func skippedIn(dir string) map[string]bool {
	files, err := filepath.Glob(filepath.Join(dir, "*_test.go"))
	if err != nil {
		fail("%v", err)
	}
	skipped := map[string]bool{}
	fset := token.NewFileSet()
	for _, path := range files {
		// The go tool ignores files starting with . or _ (an editor's lock file).
		if base := filepath.Base(path); strings.HasPrefix(base, ".") || strings.HasPrefix(base, "_") {
			continue
		}
		file, err := parser.ParseFile(fset, path, nil, parser.SkipObjectResolution)
		if err != nil {
			fail("%v", err)
		}
		testing := testingName(file)
		for _, decl := range file.Decls {
			fn, ok := decl.(*ast.FuncDecl)
			if !ok || fn.Recv != nil || !isTestName(fn.Name.Name) {
				continue
			}
			name := fn.Name.Name
			if all, seen := skipped[name]; seen {
				skipped[name] = all && skipsFirst(fn, testing)
			} else {
				skipped[name] = skipsFirst(fn, testing)
			}
		}
	}
	return skipped
}

// testingName returns the name the file imports "testing" under, or "" when it
// does not import it (or imports it as _ or .).
func testingName(file *ast.File) string {
	for _, spec := range file.Imports {
		if spec.Path.Value != `"testing"` {
			continue
		}
		switch {
		case spec.Name == nil:
			return "testing"
		case spec.Name.Name == "_" || spec.Name.Name == ".":
			return ""
		}
		return spec.Name.Name
	}
	return ""
}

func isTestName(name string) bool {
	return strings.HasPrefix(name, "Test") || strings.HasPrefix(name, "Fuzz")
}

// skipsFirst reports whether fn is a test or fuzz function whose first
// statement skips it through its own testing parameter.
func skipsFirst(fn *ast.FuncDecl, testing string) bool {
	if testing == "" || fn.Recv != nil || fn.Body == nil || len(fn.Body.List) == 0 {
		return false
	}
	param := testingParam(fn.Type.Params, testing)
	if param == "" {
		return false
	}
	stmt, ok := fn.Body.List[0].(*ast.ExprStmt)
	if !ok {
		return false
	}
	call, ok := stmt.X.(*ast.CallExpr)
	if !ok {
		return false
	}
	sel, ok := call.Fun.(*ast.SelectorExpr)
	if !ok {
		return false
	}
	recv, ok := sel.X.(*ast.Ident)
	if !ok || recv.Name != param {
		return false
	}
	switch sel.Sel.Name {
	case "Skip", "Skipf", "SkipNow":
		return true
	}
	return false
}

// testingParam returns the name of the single parameter when it has type
// *<testing>.T or *<testing>.F, and "" otherwise.
func testingParam(params *ast.FieldList, testing string) string {
	if params == nil || len(params.List) != 1 || len(params.List[0].Names) != 1 {
		return ""
	}
	field := params.List[0]
	star, ok := field.Type.(*ast.StarExpr)
	if !ok {
		return ""
	}
	sel, ok := star.X.(*ast.SelectorExpr)
	if !ok {
		return ""
	}
	pkg, ok := sel.X.(*ast.Ident)
	if !ok || pkg.Name != testing || (sel.Sel.Name != "T" && sel.Sel.Name != "F") {
		return ""
	}
	return field.Names[0].Name
}
