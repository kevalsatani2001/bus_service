{{flutter_js}}
{{flutter_build_config}}
if (window._flutter && _flutter.buildConfig && Array.isArray(_flutter.buildConfig.builds)) {
  _flutter.buildConfig.builds.forEach(function (b) {
    if (b.mainJsPath && !b.mainJsPath.includes('?')) {
      b.mainJsPath = b.mainJsPath + '?v=20261204_5';
    }
  });
}
_flutter.loader.load({
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}}
  }
});
