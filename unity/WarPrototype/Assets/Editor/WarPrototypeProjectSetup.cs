using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEditor.Build.Reporting;
using UnityEngine;
using UnityEngine.SceneManagement;
using System.IO;

namespace QuizRooms.WarPrototype.Editor
{
    public static class WarPrototypeProjectSetup
    {
        private const string SceneFolder = "Assets/Scenes";
        private const string ScenePath = SceneFolder + "/WarPrototype.unity";

        [MenuItem("Quiz Rooms War/Setup or Rebuild Prototype Scene")]
        public static void SetupPrototypeScene()
        {
            if (!AssetDatabase.IsValidFolder(SceneFolder))
                AssetDatabase.CreateFolder("Assets", "Scenes");

            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            scene.name = "WarPrototype";

            // WarPrototypeBootstrap is created automatically after scene load.
            // Keeping this scene intentionally empty avoids serializing generated runtime objects.
            EditorSceneManager.SaveScene(scene, ScenePath);

            EditorBuildSettings.scenes = new[]
            {
                new EditorBuildSettingsScene(ScenePath, true)
            };

            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();
            EditorUtility.DisplayDialog(
                "Quiz Rooms War",
                "Prototype scene created and added to Build Settings. Enter Play mode to generate the arena.",
                "OK");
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
