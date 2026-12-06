// Filters the lines of the JUnit Platform console launcher's
// `discover --details=flat` so that disabled tests no longer count: reads the
// lines on stdin and writes them to stdout in order, except the lines of tests
// that are disabled. Run it with the test classes on the classpath (a single-file
// source launch, no compile step; needs Java 11 or newer):
//
//   java -cp <test classpath> DisabledTests.java < discover-output
//
// A test line ends in ` ([engine:...]/[class:X]/...)` and its last segment is a
// method, test-template, test-factory, test or property. Every other line passes
// through unchanged. A test is disabled when @Disabled (JUnit Jupiter or jqwik) or
// @Ignore (JUnit 4), directly or as a meta-annotation, is on its class, a class
// it is nested in (as many levels as the ID has nesting segments; a static nested
// class runs on its own), or any method of that name in its class, superclasses or
// their interfaces (any overload disabled drops the test, so a mistake fails loud, never
// falsely green; so does a test that overrides a @Disabled method of a superclass: it
// runs, but is dropped and shows uncovered, so rename the override or drop the base
// method's @Disabled). A class-level @Disabled counts
// on the class or an interface it implements, not on a superclass (neither annotation
// is inherited).
// Classes load without initialization, so static initializers do not run. A class
// that cannot be loaded is an error: `disabled-tests: ...` on stderr, exit 1.

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.io.PrintStream;
import java.lang.annotation.Annotation;
import java.lang.reflect.Method;
import java.nio.charset.StandardCharsets;
import java.util.HashSet;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public class DisabledTests {

    private static final Set<String> DISABLING = Set.of(
            "org.junit.jupiter.api.Disabled", "org.junit.Ignore", "net.jqwik.api.Disabled");

    private static final Set<String> TEST_TYPES =
            Set.of("method", "test-template", "test-factory", "test", "property");

    private static final Pattern TEST_LINE = Pattern.compile("^.* \\((\\[engine:[^\\]]*\\](?:/\\[.*\\])*)\\)$");

    public static void main(String[] args) throws Exception {
        BufferedReader in = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8));
        PrintStream out = new PrintStream(System.out, false, StandardCharsets.UTF_8);
        String line;
        while ((line = in.readLine()) != null) {
            if (!isDisabled(line)) {
                out.println(line);
            }
        }
        out.flush();
    }

    private static boolean isDisabled(String line) {
        Matcher m = TEST_LINE.matcher(line);
        if (!m.matches()) {
            return false;
        }
        String[] segments = m.group(1).split("/(?=\\[)");
        String last = segments[segments.length - 1];
        int colon = last.indexOf(':');
        if (!last.startsWith("[") || !last.endsWith("]") || colon < 0) {
            return false;
        }
        if (!TEST_TYPES.contains(last.substring(1, colon))) {
            return false;
        }
        String value = last.substring(colon + 1, last.length() - 1);
        int paren = value.indexOf('(');
        if (paren < 0) {
            return false; // a container such as a Vintage parameter group, no method to look up
        }
        String method = value.substring(0, paren);
        String valueClass = null;
        if (last.startsWith("[test:") && value.endsWith(")")) {
            // Vintage: the test's own class, which differs from the runner's under Suite or Enclosed
            String inParens = value.substring(value.lastIndexOf('(') + 1, value.length() - 1);
            if (inParens.matches("[\\w$.]+")) {
                try {
                    load(inParens);
                    valueClass = inParens;
                } catch (ClassNotFoundException | LinkageError e) {
                    valueClass = null; // not a class (a Cucumber scenario name): use the runner's
                }
            }
        }
        int pct = method.indexOf("%5B");
        if (pct >= 0) {
            method = method.substring(0, pct);
        }

        String testClass = null;
        int nesting = 0; // enclosing classes that really enclose this test: one per nesting segment
        for (int i = 1; i < segments.length - 1; i++) {
            String s = segments[i];
            int c = s.indexOf(':');
            if (c < 0 || !s.endsWith("]")) {
                continue;
            }
            String type = s.substring(1, c);
            String v = s.substring(c + 1, s.length() - 1);
            if (type.equals("class") || type.equals("runner")) {
                if (type.equals("class") && testClass != null) {
                    nesting++; // jqwik nests a group as another [class:...] with the full name
                }
                testClass = v;
            } else if (type.equals("nested-class") && testClass != null) {
                testClass = testClass + "$" + v;
                nesting++;
            }
        }
        if (testClass == null) {
            return false;
        }
        if (valueClass != null) {
            testClass = valueClass;
            nesting = 0;
        }

        String lookup = testClass;
        int hash = method.indexOf('#');
        if (hash >= 0) {
            lookup = method.substring(0, hash);
            method = method.substring(hash + 1);
        }

        try {
            Class<?> cls = load(testClass);
            Class<?> c = cls;
            for (int level = 0; c != null && level <= nesting; level++, c = c.getEnclosingClass()) {
                if (disablingClass(c, new HashSet<>())) {
                    return true;
                }
            }
            return disablingMethod(load(lookup), method, new HashSet<>());
        } catch (ClassNotFoundException | LinkageError e) {
            System.err.println("disabled-tests: cannot load " + e.getMessage()
                    + " (" + e.getClass().getSimpleName() + ") for test line: " + line);
            System.exit(1);
            return false;
        }
    }

    // @Disabled on the class or an interface it implements, not a superclass (not @Inherited).
    private static boolean disablingClass(Class<?> c, Set<Class<?>> seen) {
        if (c == null || !seen.add(c)) {
            return false;
        }
        if (disabling(c.getAnnotations())) {
            return true;
        }
        for (Class<?> i : c.getInterfaces()) {
            if (disablingClass(i, seen)) {
                return true;
            }
        }
        return false;
    }

    // A disabled method of that name on the class, its superclasses or their interfaces.
    private static boolean disablingMethod(Class<?> k, String method, Set<Class<?>> seen) {
        if (k == null || !seen.add(k)) {
            return false;
        }
        for (Method candidate : k.getDeclaredMethods()) {
            if (candidate.getName().equals(method) && disabling(candidate.getAnnotations())) {
                return true;
            }
        }
        for (Class<?> i : k.getInterfaces()) {
            if (disablingMethod(i, method, seen)) {
                return true;
            }
        }
        return disablingMethod(k.getSuperclass(), method, seen);
    }

    private static Class<?> load(String name) throws ClassNotFoundException {
        return Class.forName(name, false, DisabledTests.class.getClassLoader());
    }

    private static boolean disabling(Annotation[] annotations) {
        Set<Class<? extends Annotation>> visited = new HashSet<>();
        for (Annotation a : annotations) {
            if (disabling(a.annotationType(), visited)) {
                return true;
            }
        }
        return false;
    }

    private static boolean disabling(Class<? extends Annotation> type, Set<Class<? extends Annotation>> visited) {
        if (!visited.add(type)) {
            return false;
        }
        if (DISABLING.contains(type.getName())) {
            return true;
        }
        for (Annotation meta : type.getAnnotations()) {
            if (disabling(meta.annotationType(), visited)) {
                return true;
            }
        }
        return false;
    }
}
