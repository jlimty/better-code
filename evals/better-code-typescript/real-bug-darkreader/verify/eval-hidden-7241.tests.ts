// Hidden checks for the better-code eval (darkreader issue #7238). They are
// copied in after the agent's run and are never shown to it. Upstream's test
// has one `==` that ends in a quote; these check that no run of `=` inside a
// line splits a block, whatever follows it, and that real delimiter lines still
// split, indented or only two `=` long. A fix that only raises the
// minimum to three `=`, or skips `=` before a quote, fails them.
import {indexSitesFixesConfig, getSitesFixesFor} from '../../../src/generators/utils/parse';
import type {SitesFixesParserOptions} from '../../../src/generators/utils/parse';

interface Fix {
    url: string[];
    css: string;
}

const options: SitesFixesParserOptions<Fix> = {
    commands: ['CSS'],
    getCommandPropName: (command) => (command === 'CSS' ? 'css' : undefined as unknown as keyof Fix),
    parseCommandValue: (_, value) => value.trim(),
};

function fixesFor(url: string, config: string) {
    const index = indexSitesFixesConfig<Fix>(config);
    return {index, fixes: getSitesFixesFor(url, config, index, options)};
}

test('eval hidden: runs of = inside CSS lines do not split a block', () => {
    const css = [
        '.a { background: url(data:image/png;base64,AAAA==) }',
        '.b[title="x==="] { color: red }',
        '.c::after { content: "====" }',
        '.d { background: url("data:image/gif;base64,R0lG==") }',
    ].join('\n');
    const config = ['*', '', 'CSS', 'body {}', '', '====================', '', 'example.com', '', 'CSS', css, ''].join('\n');
    const {index, fixes} = fixesFor('www.example.com', config);
    expect(Object.keys(index.domainPatterns).sort((a, b) => a.localeCompare(b))).toEqual(['*']);
    expect(Object.keys(index.domains).sort((a, b) => a.localeCompare(b))).toEqual(['example.com']);
    expect(fixes).toEqual([{url: ['*'], css: 'body {}'}, {url: ['example.com'], css}]);
});

test('eval hidden: delimiter lines still split, indented or two long', () => {
    const config = [
        '*', '', 'CSS', 'body {}', '',
        '  =====  ',
        '', 'one.com', '', 'CSS', '.one {}', '',
        '==',
        '', 'two.com', '', 'CSS', '.two { background: url(data:x;base64,QQ==) }', '',
    ].join('\n');
    const {index} = fixesFor('one.com', config);
    expect(Object.keys(index.domains).sort((a, b) => a.localeCompare(b))).toEqual(['one.com', 'two.com']);
    expect(fixesFor('one.com', config).fixes.map((f) => f.css)).toEqual(['body {}', '.one {}']);
    expect(fixesFor('two.com', config).fixes.map((f) => f.css)).toEqual(['body {}', '.two { background: url(data:x;base64,QQ==) }']);
});
