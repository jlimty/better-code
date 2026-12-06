#!/bin/sh
# Fixture tests for skills/better-code-java/templates/DisabledTests.java. Compiles
# stand-in annotations and test classes into a temp directory, feeds the helper
# hand-written `discover --details=flat` lines, and compares its stdout. Prints
# PASS or FAIL per case. Exits 1 if any case failed. Run from anywhere:
#   sh scripts/test-disabled-tests.sh
# JDK: $JAVA_HOME, else the runtime `mvn -v` reports, else java/javac on PATH.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
HELPER="$here/../skills/better-code-java/templates/DisabledTests.java"

jdk=
if [ -n "${JAVA_HOME:-}" ]; then
  jdk=$JAVA_HOME
elif command -v mvn > /dev/null 2>&1; then
  jdk=$(mvn -v 2> /dev/null | sed -n 's/^Java version:.*runtime: //p' | head -n 1)
fi
if [ -n "$jdk" ]; then
  JAVAC="$jdk/bin/javac"
  JAVA="$jdk/bin/java"
else
  JAVAC=javac
  JAVA=java
fi
if ! "$JAVAC" -version > /dev/null 2>&1; then
  echo "test-disabled-tests: no JDK found" >&2
  exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

# --- fixture classes ---

src="$work/src"
classes="$work/classes"
mkdir -p "$src/org/junit/jupiter/api/condition" "$src/net/jqwik/api" "$src/com/x" "$classes"

for a in org.junit.jupiter.api.Disabled org.junit.Ignore net.jqwik.api.Disabled \
  org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable; do
  pkg=${a%.*}
  name=${a##*.}
  cat > "$src/$(echo "$a" | tr . /).java" <<JAVA
package $pkg;
import java.lang.annotation.*;
@Retention(RetentionPolicy.RUNTIME)
public @interface $name {}
JAVA
done

cat > "$src/com/x/Later.java" <<'JAVA'
package com.x;
import java.lang.annotation.*;
@Retention(RetentionPolicy.RUNTIME)
@org.junit.jupiter.api.Disabled
public @interface Later {}
JAVA

cat > "$src/com/x/Fixtures.java" <<'JAVA'
package com.x;
import org.junit.jupiter.api.Disabled;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
public class Fixtures {}
class JupiterTest {
  void book1_plain() {}
  @Disabled void book2_disabled() {}
  @Later void book3_meta() {}
  void book7_over() {}
  @Disabled void book7_over(int n) {}
  @EnabledIfEnvironmentVariable void book10_c() {}
}
@Disabled class DisabledClassTest { void book4_x() {} }
@Disabled class OuterTest { class Inner { void book5_x() {} } }
class BaseTest { @Disabled void book6_x() {} }
class SubTest extends BaseTest {}
class VintageTest {
  @org.junit.Ignore public void book8_v() {}
  public void book13_v() {}
}
class AllTests {}
@Disabled abstract class DisabledBase {}
class SubOfDisabledTest extends DisabledBase { void book22_sub() {} }
@org.junit.Ignore abstract class IgnoredBase {}
class SubOfIgnoredTest extends IgnoredBase { public void book23_sub() {} }
interface IfaceContract {
  @Disabled default void book20_iface() {}
  default void book22_iface() {}
}
class IfaceImplTest implements IfaceContract {}
@Disabled interface DisabledIface {}
class ClassIfaceTest implements DisabledIface { void book21_x() {} }
@Disabled class OuterStatic { static class InnerTest { void book14_x() {} } }
@Disabled class JqwikOuter { class Grp { void book15_g(int n) {} } }
class JqwikTests { @net.jqwik.api.Disabled void book9_p(int n) {} }
class BoomTest {
  static { if (true) throw new IllegalStateException("static init ran"); }
  void book11_x() {}
}
JAVA

find "$src" -name '*.java' > "$work/sources"
"$JAVAC" -d "$classes" "@$work/sources" || {
  echo "test-disabled-tests: fixture compilation failed" >&2
  exit 1
}

# run NAME INPUT: writes INPUT (printf format) to NAME/in, runs the helper, and
# sets $status, $out (stdout) and $err (stderr).
run() {
  d="$work/case-$1"
  mkdir -p "$d"
  printf '%b' "$2" > "$d/in"
  status=0
  "$JAVA" -cp "$classes" "$HELPER" < "$d/in" > "$d/out" 2> "$d/err" || status=$?
  out=$(cat "$d/out")
  err=$(cat "$d/err")
}

# expect_out NAME WANT (printf format): exit 0 and stdout equals WANT.
expect_out() {
  want=$(printf '%b' "$2")
  if [ "$status" -ne 0 ]; then
    fail "$1" "exit $status; stderr: $err"
  elif [ "$out" != "$want" ]; then
    fail "$1" "stdout: $out; want: $want"
  else
    pass "$1"
  fi
}

# --- cases ---

J='[engine:junit-jupiter]'

run drops_disabled_method "JupiterTest ($J/[class:com.x.JupiterTest])\nbook1_plain() ($J/[class:com.x.JupiterTest]/[method:book1_plain()])\nbook2_disabled() ($J/[class:com.x.JupiterTest]/[method:book2_disabled()])\n[         2 tests found      ]\n"
expect_out drops_disabled_method "JupiterTest ($J/[class:com.x.JupiterTest])\nbook1_plain() ($J/[class:com.x.JupiterTest]/[method:book1_plain()])\n[         2 tests found      ]\n"

run meta_annotation "book3_meta() ($J/[class:com.x.JupiterTest]/[method:book3_meta()])\n"
expect_out meta_annotation ''

run disabled_class "book4_x() ($J/[class:com.x.DisabledClassTest]/[method:book4_x()])\n"
expect_out disabled_class ''

run nested_in_disabled_outer "book5_x() ($J/[class:com.x.OuterTest]/[nested-class:Inner]/[method:book5_x()])\n"
expect_out nested_in_disabled_outer ''

run inherited_disabled_method "book6_x() ($J/[class:com.x.SubTest]/[method:com.x.BaseTest#book6_x()])\n"
expect_out inherited_disabled_method ''

run overload_any_disabled "book7_over(int) ($J/[class:com.x.JupiterTest]/[test-template:book7_over(int)])\nbook7_over() ($J/[class:com.x.JupiterTest]/[method:book7_over()])\n"
expect_out overload_any_disabled ''

V='[engine:junit-vintage]'
run vintage_ignore "VintageTest ($V/[runner:com.x.VintageTest])\nbook8_v ($V/[runner:com.x.VintageTest]/[test:book8_v(com.x.VintageTest)])\n[0] ($V/[runner:com.x.VintageTest]/[test:%5B0%5D])\nbook8_v[0] ($V/[runner:com.x.VintageTest]/[test:%5B0%5D]/[test:book8_v%5B0%5D(com.x.VintageTest)])\n"
expect_out vintage_ignore "VintageTest ($V/[runner:com.x.VintageTest])\n[0] ($V/[runner:com.x.VintageTest]/[test:%5B0%5D])\n"

run vintage_suite_ignore "book8_v ($V/[runner:com.x.AllTests]/[test:com.x.VintageTest]/[test:book8_v(com.x.VintageTest)])\nbook8_v[0: f(1)] ($V/[runner:com.x.AllTests]/[test:com.x.VintageTest]/[test:book8_v%5B0%3A f(1)%5D(com.x.VintageTest)])\n"
expect_out vintage_suite_ignore ''

run vintage_suite_kept "book13_v ($V/[runner:com.x.AllTests]/[test:com.x.VintageTest]/[test:book13_v(com.x.VintageTest)])\n"
expect_out vintage_suite_kept "book13_v ($V/[runner:com.x.AllTests]/[test:com.x.VintageTest]/[test:book13_v(com.x.VintageTest)])\n"

run static_nested_in_disabled_outer_kept "book14_x() ($J/[class:com.x.OuterStatic\$InnerTest]/[method:book14_x()])\n"
expect_out static_nested_in_disabled_outer_kept "book14_x() ($J/[class:com.x.OuterStatic\$InnerTest]/[method:book14_x()])\n"

run jqwik_group_in_disabled "book15 g ([engine:jqwik]/[class:com.x.JqwikOuter]/[class:com.x.JqwikOuter\$Grp]/[property:book15_g(int)])\n"
expect_out jqwik_group_in_disabled ''

run jqwik_disabled "book9 p ([engine:jqwik]/[class:com.x.JqwikTests]/[property:book9_p(int)])\n"
expect_out jqwik_disabled ''

run interface_default_method_disabled "book20_iface() ($J/[class:com.x.IfaceImplTest]/[method:book20_iface()])\n"
expect_out interface_default_method_disabled ''

run interface_default_method_enabled_kept "book22_iface() ($J/[class:com.x.IfaceImplTest]/[method:book22_iface()])\n"
expect_out interface_default_method_enabled_kept "book22_iface() ($J/[class:com.x.IfaceImplTest]/[method:book22_iface()])\n"

run disabled_interface_on_class "book21_x() ($J/[class:com.x.ClassIfaceTest]/[method:book21_x()])\n"
expect_out disabled_interface_on_class ''

run vintage_value_class_not_loadable_falls_back "book8_v ($V/[runner:com.x.VintageTest]/[test:book8_v(Scenario)])\n"
expect_out vintage_value_class_not_loadable_falls_back ''

run subclass_of_disabled_base_kept "book22_sub() ($J/[class:com.x.SubOfDisabledTest]/[method:book22_sub()])\n"
expect_out subclass_of_disabled_base_kept "book22_sub() ($J/[class:com.x.SubOfDisabledTest]/[method:book22_sub()])\n"

run subclass_of_ignored_base_kept "book23_sub ($V/[runner:com.x.SubOfIgnoredTest]/[test:book23_sub(com.x.SubOfIgnoredTest)])\n"
expect_out subclass_of_ignored_base_kept "book23_sub ($V/[runner:com.x.SubOfIgnoredTest]/[test:book23_sub(com.x.SubOfIgnoredTest)])\n"

run keeps_conditional "book10_c() ($J/[class:com.x.JupiterTest]/[method:book10_c()])\n"
expect_out keeps_conditional "book10_c() ($J/[class:com.x.JupiterTest]/[method:book10_c()])\n"

run static_init_not_run "book11_x() ($J/[class:com.x.BoomTest]/[method:book11_x()])\n"
expect_out static_init_not_run "book11_x() ($J/[class:com.x.BoomTest]/[method:book11_x()])\n"

run unloadable_class "book12_x() ($J/[class:com.x.Missing]/[method:book12_x()])\n"
if [ "$status" -ne 1 ]; then
  fail unloadable_class "exit $status, want 1; stdout: $out"
else
  case $err in
    *disabled-tests:*com.x.Missing*) pass unloadable_class ;;
    *) fail unloadable_class "stderr: $err" ;;
  esac
fi

if [ "$failures" -ne 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
