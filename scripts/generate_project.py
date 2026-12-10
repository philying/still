#!/usr/bin/env python3
"""A deterministic, dependency-free Xcode project generator for this repository."""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
objects = {}
def uid(name): return hashlib.sha256(name.encode()).hexdigest()[:24].upper()
def put(identifier, isa, **fields):
    key = uid(identifier)
    objects[key] = {'isa': isa, **fields}
    return key
def dump(value):
    if isinstance(value, dict): return '{ ' + ' '.join(f'{json.dumps(str(k))} = {dump(v)};' for k, v in value.items()) + ' }'
    if isinstance(value, list): return '( ' + ', '.join(dump(v) for v in value) + ' )'
    return json.dumps(str(value), ensure_ascii=False)

def build_config(name, settings):
    return put(name, 'XCConfigurationList', buildConfigurations=[put(f'{name}-{kind}', 'XCBuildConfiguration', name=kind, buildSettings={**settings, 'ONLY_ACTIVE_ARCH': 'YES' if kind == 'Debug' else 'NO', 'SWIFT_OPTIMIZATION_LEVEL': '-Onone' if kind == 'Debug' else '-O', 'SWIFT_ACTIVE_COMPILATION_CONDITIONS': '$(inherited) DEBUG' if kind == 'Debug' else '$(inherited)', 'ENABLE_TESTABILITY': 'YES' if kind == 'Debug' else 'NO'}) for kind in ['Debug', 'Release']], defaultConfigurationIsVisible=0, defaultConfigurationName='Release')

package = put('package', 'XCLocalSwiftPackageReference', relativePath='.')
core = put('core-product', 'XCSwiftPackageProductDependency', package=package, productName='AuthenticatorCore')
application = put('application-product', 'XCSwiftPackageProductDependency', package=package, productName='AuthenticatorApplication')
files = []
def file(path, kind):
    ref = put(path, 'PBXFileReference', lastKnownFileType=kind, path=path, sourceTree='<group>')
    files.append(ref)
    return ref
def build(ref, prefix): return put(prefix + ref, 'PBXBuildFile', fileRef=ref)
app_sources = [file(str(p.relative_to(ROOT)), 'sourcecode.swift') for p in sorted((ROOT/'Still').glob('*.swift'))]
test_sources = [file(str(p.relative_to(ROOT)), 'sourcecode.swift') for p in sorted((ROOT/'Tests').rglob('*.swift'))]
ui_sources = [file(str(p.relative_to(ROOT)), 'sourcecode.swift') for p in sorted((ROOT/'StillUITests').glob('*.swift'))]
resources = [file('Still/Resources/Colors.xcassets', 'folder.assetcatalog'), file('Still/Resources/Localizable.xcstrings', 'text.json.xcstrings')]
store_config = file("StoreKit/Still.storekit", "text")
localized = [put('privacy-'+lang,'PBXFileReference',lastKnownFileType='text.plist.strings',name=lang,path=f'Still/Resources/{lang}.lproj/InfoPlist.strings',sourceTree='<group>') for lang in ['en','zh-Hans']]
privacy = put('privacy', 'PBXVariantGroup', children=localized,name='InfoPlist.strings',sourceTree='<group>')
files.append(privacy);resources.append(privacy)
products=[];targets=[]
for name, product_type, extension, sources in [('Still','com.apple.product-type.application','app',app_sources),('AuthenticatorCoreTests','com.apple.product-type.bundle.unit-test','xctest',test_sources),('StillUITests','com.apple.product-type.bundle.ui-testing','xctest',ui_sources)]:
    product=put(name+'-product','PBXFileReference',explicitFileType='wrapper.application' if extension=='app' else 'wrapper.cfbundle',path=name+'.'+extension,sourceTree='BUILT_PRODUCTS_DIR');products.append(product)
    phases=[put(name+'-sources','PBXSourcesBuildPhase',buildActionMask=2147483647,files=[build(ref,name) for ref in sources],runOnlyForDeploymentPostprocessing=0)]
    frameworks=[]
    if name!='StillUITests':frameworks=[put(name+'-core','PBXBuildFile',productRef=core), put(name+'-application','PBXBuildFile',productRef=application)]
    phases.append(put(name+'-frameworks','PBXFrameworksBuildPhase',buildActionMask=2147483647,files=frameworks,runOnlyForDeploymentPostprocessing=0))
    if name=='Still':phases.append(put('resources','PBXResourcesBuildPhase',buildActionMask=2147483647,files=[build(ref,'resource') for ref in resources],runOnlyForDeploymentPostprocessing=0))
    if name=='StillUITests':
        phases.append(put('ui-resources','PBXResourcesBuildPhase',buildActionMask=2147483647,files=[build(store_config,'ui-resource')],runOnlyForDeploymentPostprocessing=0))
    settings={'PRODUCT_BUNDLE_IDENTIFIER':'design.still.'+name.lower(), 'MARKETING_VERSION':'0.1.0','CURRENT_PROJECT_VERSION':'1','PRODUCT_NAME':'$(TARGET_NAME)','SWIFT_VERSION':'6.0','IPHONEOS_DEPLOYMENT_TARGET':'17.0','TARGETED_DEVICE_FAMILY':'1,2','SDKROOT':'iphoneos','SUPPORTED_PLATFORMS':'iphoneos iphonesimulator','CODE_SIGN_STYLE':'Automatic','GENERATE_INFOPLIST_FILE':'YES','SWIFT_EMIT_LOC_STRINGS':'NO'}
    if name=='Still':settings.update({'ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon','DEVELOPMENT_TEAM':'5257U47Z24','GENERATE_INFOPLIST_FILE':'NO','INFOPLIST_FILE':'Still/Info.plist','CODE_SIGN_ENTITLEMENTS':'Still/Still.entitlements'})
    if name=='StillUITests':settings['TEST_TARGET_NAME']='Still'
    dependencies=[]
    if name=='StillUITests':
        proxy=put('ui-proxy','PBXContainerItemProxy',containerPortal=uid('project'),proxyType=1,remoteGlobalIDString=uid('target-Still'),remoteInfo='Still')
        dependencies=[put('ui-dependency','PBXTargetDependency',target=uid('target-Still'),targetProxy=proxy)]
    target=put('target-'+name,'PBXNativeTarget',name=name,productName=name,productReference=product,productType=product_type,buildConfigurationList=build_config(name+'-config',settings),buildPhases=phases,buildRules=[],dependencies=dependencies,packageProductDependencies=[core,application] if name!='StillUITests' else [])
    targets.append(target)
group=put('main-group','PBXGroup',children=files+[put('products','PBXGroup',children=products,name='Products',sourceTree='<group>')],sourceTree='<group>')
project=put('project','PBXProject',attributes={'BuildIndependentTargetsInParallel':'YES','LastUpgradeCheck':'2710'},buildConfigurationList=build_config('project-config',{'CLANG_ENABLE_MODULES':'YES','SWIFT_VERSION':'6.0'}),compatibilityVersion='Xcode 14.0',developmentRegion='en',knownRegions=['en','zh-Hans','Base'],mainGroup=group,productRefGroup=uid('products'),projectDirPath='',projectRoot='',targets=targets,packageReferences=[package])
destination=ROOT/'Still.xcodeproj';destination.mkdir(exist_ok=True)
(destination/'project.pbxproj').write_text('// !$*UTF8*$!\n'+dump({'archiveVersion':1,'classes':{},'objectVersion':60,'objects':objects,'rootObject':project})+'\n')
schemes=destination/'xcshareddata/xcschemes';schemes.mkdir(parents=True,exist_ok=True)
def reference(name):return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid("target-"+name)}" BuildableName="{name}.{"app" if name=="Still" else "xctest"}" BlueprintName="{name}" ReferencedContainer="container:Still.xcodeproj"/>'
scheme=f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2710" version="1.7">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{reference('Still')}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" codeCoverageEnabled="YES" onlyGenerateCoverageForSpecifiedTargets="NO"><Testables><TestableReference skipped="NO">{reference('AuthenticatorCoreTests')}</TestableReference><TestableReference skipped="NO">{reference('StillUITests')}</TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference('Still')}</BuildableProductRunnable><StoreKitConfigurationFileReference identifier="../../StoreKit/Still.storekit"/></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference('Still')}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>'''
(schemes/'Still.xcscheme').write_text(scheme)
print('Generated Still.xcodeproj with application, unit-test and UI-test targets.')
