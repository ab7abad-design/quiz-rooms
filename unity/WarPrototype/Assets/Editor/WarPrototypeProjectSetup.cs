using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEditor.Build.Reporting;
using UnityEngine;
using UnityEngine.SceneManagement;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;
using QuizRooms.WarPrototype;
using System.IO;

namespace QuizRooms.WarPrototype.Editor
{
    public static class WarPrototypeProjectSetup
    {
        private const string SceneFolder = "Assets/Scenes";
        private const string ScenePath = SceneFolder + "/WarPrototype.unity";
        private const string RuntimeMaterialFolder = "Assets/Resources/WarPrototype";
        private const string RuntimeMaterialPath = RuntimeMaterialFolder + "/RuntimeLit.mat";

        [MenuItem("Quiz Rooms War/Setup or Rebuild Prototype Scene")]
        public static void SetupPrototypeScene()
        {
            if (!AssetDatabase.IsValidFolder(SceneFolder))
                AssetDatabase.CreateFolder("Assets", "Scenes");

            EnsureMobileRenderPipeline();
            EnsureRuntimeMaterialTemplate();

            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            scene.name = "WarPrototype";

            // Keep an explicit scene reference to the bootstrap component.
            // This prevents Unity's managed-code stripping from removing the
            // runtime-generated arena entry point in release/IL2CPP builds.
            var bootstrapObject = new GameObject("WarPrototypeBootstrap");
            bootstrapObject.AddComponent<WarPrototypeBootstrap>();

            EditorSceneManager.SaveScene(scene, ScenePath);

            EditorBuildSettings.scenes = new[]
            {
                new EditorBuildSettingsScene(ScenePath, true)
            };

            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();
            if (!Application.isBatchMode)
            {
                EditorUtility.DisplayDialog(
                    "Quiz Rooms War",
                    "Prototype scene created and added to Build Settings. Enter Play mode to generate the arena.",
                    "OK");
            }
        }

        private static void EnsureRuntimeMaterialTemplate()
        {
            // A material asset keeps a serialized shader reference in the player
            // build. Runtime-only Shader.Find calls can be stripped by IL2CPP.
            if (!AssetDatabase.IsValidFolder("Assets/Resources"))
                AssetDatabase.CreateFolder("Assets", "Resources");
            if (!AssetDatabase.IsValidFolder(RuntimeMaterialFolder))
                AssetDatabase.CreateFolder("Assets/Resources", "WarPrototype");

            Shader shader = Shader.Find("Universal Render Pipeline/Lit");
            if (shader == null)
                throw new System.InvalidOperationException(
                    "Universal Render Pipeline/Lit shader was not found while preparing the War prototype.");

            Material material = AssetDatabase.LoadAssetAtPath<Material>(RuntimeMaterialPath);
            if (material == null)
            {
                material = new Material(shader);
                material.name = "WarPrototype Runtime Lit";
                AssetDatabase.CreateAsset(material, RuntimeMaterialPath);
            }
            else if (material.shader != shader)
            {
                material.shader = shader;
                EditorUtility.SetDirty(material);
            }
            AssetDatabase.SaveAssets();
        }

        private static void EnsureMobileRenderPipeline()
        {
            const string settingsFolder = "Assets/Settings";
            const string rendererPath = settingsFolder + "/WarMobileRenderer.asset";
            const string pipelinePath = settingsFolder + "/WarMobilePipeline.asset";

            if (!AssetDatabase.IsValidFolder(settingsFolder))
                AssetDatabase.CreateFolder("Assets", "Settings");

            var pipelineGuids = AssetDatabase.FindAssets("t:UniversalRenderPipelineAsset");
            UniversalRenderPipelineAsset pipeline = null;
            if (pipelineGuids.Length > 0)
            {
                string existingPath = AssetDatabase.GUIDToAssetPath(pipelineGuids[0]);
                pipeline = AssetDatabase.LoadAssetAtPath<UniversalRenderPipelineAsset>(existingPath);
            }

            if (pipeline == null)
            {
                var renderer = AssetDatabase.LoadAssetAtPath<UniversalRendererData>(rendererPath);
                if (renderer == null)
                {
                    renderer = ScriptableObject.CreateInstance<UniversalRendererData>();
                    renderer.name = "War Mobile Renderer";
                    AssetDatabase.CreateAsset(renderer, rendererPath);
                }

                pipeline = UniversalRenderPipelineAsset.Create(renderer);
                pipeline.name = "War Mobile Pipeline";
                pipeline.renderScale = 0.9f;
                pipeline.supportsHDR = false;
                pipeline.msaaSampleCount = 2;
                AssetDatabase.CreateAsset(pipeline, pipelinePath);
            }

            GraphicsSettings.defaultRenderPipeline = pipeline;
            QualitySettings.renderPipeline = pipeline;
            QualitySettings.antiAliasing = 2;
            QualitySettings.shadowDistance = 35f;
            QualitySettings.vSyncCount = 0;
            AssetDatabase.SaveAssets();
        }

        [MenuItem("Quiz Rooms War/Prepare and Export for Flutter Android")]
        public static void PrepareAndExportForFlutter()
        {
            SetupPrototypeScene();

            if (!BuildPipeline.IsBuildTargetSupported(BuildTargetGroup.Android, BuildTarget.Android))
                throw new System.Exception("Android Build Support is not installed in this Unity editor.");

            if (EditorUserBuildSettings.activeBuildTarget != BuildTarget.Android)
            {
                if (!EditorUserBuildSettings.SwitchActiveBuildTarget(BuildTargetGroup.Android, BuildTarget.Android))
                    throw new System.Exception("Could not switch Unity to the Android build target.");
                if (Application.isBatchMode)
                    throw new System.Exception("Unity switched to Android. Run the export workflow again so the Android platform is active.");
                return;
            }

            EditorUserBuildSettings.exportAsGoogleAndroidProject = true;
            EditorUserBuildSettings.development = false;
            EditorUserBuildSettings.allowDebugging = false;
            PlayerSettings.SetScriptingBackend(BuildTargetGroup.Android, ScriptingImplementation.IL2CPP);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARMv7 | AndroidArchitecture.ARM64;
            PlayerSettings.Android.applicationEntry = AndroidApplicationEntry.Activity;
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel23;
            PlayerSettings.SetGraphicsAPIs(BuildTarget.Android, new[] { GraphicsDeviceType.OpenGLES3 });

            if (Application.isBatchMode)
            {
                // The Unity Embed package's batch exporter transforms the generated
                // Gradle project into the single unityLibrary module expected by Flutter.
                ProjectExporterBatchmode.ExportProjectAndroid();
            }
            else
            {
                EditorApplication.ExecuteMenuItem("Flutter Embed/Export project to flutter app (Android)");
            }
        }

        [MenuItem("Quiz Rooms War/Export Android Gradle Project")]
        public static void ExportAndroidGradleProject()
        {
            if (!BuildPipeline.IsBuildTargetSupported(BuildTargetGroup.Android, BuildTarget.Android))
            {
                EditorUtility.DisplayDialog(
                    "Quiz Rooms War",
                    "Android Build Support is not installed for this Unity editor. Install it from Unity Hub and try again.",
                    "OK");
                return;
            }

            string outputPath = EditorUtility.SaveFolderPanel(
                "Export Quiz Rooms War for Android",
                Path.GetFullPath("../.."),
                "WarAndroidExport");

            if (string.IsNullOrEmpty(outputPath))
                return;

            if (!EditorUserBuildSettings.SwitchActiveBuildTarget(
                    BuildTargetGroup.Android,
                    BuildTarget.Android))
            {
                EditorUtility.DisplayDialog(
                    "Quiz Rooms War",
                    "Could not switch the active build target to Android.",
                    "OK");
                return;
            }

            EditorUserBuildSettings.exportAsGoogleAndroidProject = true;
            BuildPlayerOptions options = new BuildPlayerOptions
            {
                scenes = new[] { ScenePath },
                locationPathName = outputPath,
                target = BuildTarget.Android,
                options = BuildOptions.AcceptExternalModificationsToPlayer
            };

            BuildReport report = BuildPipeline.BuildPlayer(options);
            if (report.summary.result == BuildResult.Succeeded)
            {
                EditorUtility.DisplayDialog(
                    "Quiz Rooms War",
                    "Android Gradle project exported. The Unity Library module is in the generated unityLibrary folder. Add that module to the Flutter Android host as described in docs/war-flutter-integration.md.",
                    "OK");
            }
            else
            {
                Debug.LogError("[Quiz Rooms War] Android export failed: " + report.summary.result);
                EditorUtility.DisplayDialog(
                    "Quiz Rooms War",
                    "Android export failed. Check the Unity Console for build errors.",
                    "OK");
            }
        }

        [MenuItem("Quiz Rooms War/Validate Prototype Setup")]
        public static void ValidatePrototypeSetup()
        {
            bool scriptExists = File.Exists("Assets/Scripts/WarPrototypeBootstrap.cs");
            bool sceneExists = File.Exists(ScenePath);
            bool sceneInBuild = false;

            foreach (EditorBuildSettingsScene buildScene in EditorBuildSettings.scenes)
            {
                if (buildScene.path == ScenePath && buildScene.enabled)
                {
                    sceneInBuild = true;
                    break;
                }
            }

            string report =
                "Bootstrap script: " + (scriptExists ? "Found" : "Missing") + "\\n" +
                "Prototype scene: " + (sceneExists ? "Found" : "Not generated") + "\\n" +
                "Scene in Build Settings: " + (sceneInBuild ? "Yes" : "No");

            Debug.Log("[Quiz Rooms War Setup]\\n" + report);
            EditorUtility.DisplayDialog("Prototype Setup Validation", report, "OK");
        }
    }
}
