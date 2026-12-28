using UnityEditor;
using UnityEditor.SceneManagement;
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
