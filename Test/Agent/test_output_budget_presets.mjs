import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { createRequire } from 'node:module';

const root = process.env.DORA_ENGINE_ROOT ?? process.cwd();
const require = createRequire(path.join(root, 'Tools/dora-dora/package.json'));
const ts = require('typescript');
const file = path.join(root, 'Tools/dora-dora/src/EngineConfigDialog.tsx');
const source = ts.createSourceFile(file, fs.readFileSync(file, 'utf8'), ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX);
// Evaluate the actual preset declarations, without importing the React UI.
const providerFile = path.join(root, 'Assets/Script/Lib/Agent/Config/ProviderPresets.ts');
const providers = ts.transpileModule(fs.readFileSync(providerFile,'utf8'), {
  compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS },
});
const providerContext = {exports: {}};
vm.runInNewContext(providers.outputText, providerContext, {timeout: 1000});
const {LLM_PROVIDER_PRESETS} = providerContext.exports;
assert.match(source.text, /import \{ LLM_PROVIDER_PRESETS \} from '.*\/Agent\/Config\/ProviderPresets'/);
assert.match(source.text, /maxTokens: template\.maxTokens \?\? DEFAULT_MAX_TOKENS/);
const names = new Set(['DEFAULT_MAX_TOKENS', 'BUILTIN_TEMPLATES']);
const declarations = source.statements.filter(statement => ts.isVariableStatement(statement)
  && statement.declarationList.declarations.some(declaration => names.has(declaration.name.getText(source))));
assert.equal(declarations.length, names.size, 'preset declarations changed; update the fixture extraction');
const code = ts.transpileModule(declarations.map(statement => statement.getText(source)).join('\n')
  + '\nmodule.exports = {presets: BUILTIN_TEMPLATES, maxTokens: DEFAULT_MAX_TOKENS};', { compilerOptions: { target: ts.ScriptTarget.ES2020 } }).outputText;
const context = { module: { exports: undefined }, LLM_PROVIDER_PRESETS };
vm.runInNewContext(code, context, { timeout: 1000 });
const {presets, maxTokens} = context.module.exports;
assert.equal(maxTokens, 64000);
assert(presets.length > 10);
assert.equal(presets.length, LLM_PROVIDER_PRESETS.length);
assert.equal(new Set(presets.map(preset => preset.id)).size, presets.length);
for (const preset of presets) {
  const options = JSON.parse(preset.customOptions);
  const auxiliary = options.auxiliaryOptions;
  assert(Object.keys(auxiliary).length > 0, `${preset.id}: independent reasoning configuration missing`);
  assert(!Object.hasOwn(auxiliary, 'max_tokens'), `${preset.id}: auxiliary max_tokens remains`);
  assert(!Object.hasOwn(auxiliary, 'max_completion_tokens'), `${preset.id}: auxiliary completion budget remains`);
}
for (const preset of presets) assert.equal(preset.maxTokens ?? maxTokens, 64000, preset.id);
assert.equal(JSON.parse(presets.find(preset => preset.id === 'mimo').customOptions).max_completion_tokens, 64000,
  'shared provider field selection must remain available');
console.log(`PASS: ${presets.length} Web IDE presets retain independent reasoning without auxiliary output budgets; shared defaults/provider fields preserved.`);
