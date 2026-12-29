using UnityEngine;
using UnityEngine.UI;
using UnityEngine.EventSystems;
using System.Collections;

namespace QuizRooms.WarPrototype
{
    /// <summary>
    /// Self-contained greybox vertical slice. The scene is generated at runtime
    /// so the prototype can be opened without importing external art packages.
    /// </summary>
    public class WarPrototypeBootstrap : MonoBehaviour
    {
        private Camera playerCamera;
        private CharacterController controller;
        private AudioSource audioSource;
        private GameObject muzzleFlash;
        private Light muzzleLight;
        private ParticleSystem muzzleSmoke;
        private Transform weaponViewmodel;
        private Vector3 weaponRestPosition;
        private float recoilKick;
        private Text hudText;
        private float health = 100f;
        private int ammo = 30;
        private int reserveAmmo = 90;
        private int score = 0;
        public int eliminationsToWin = 10;
        public float roundDurationSeconds = 180f;
        public bool unlimitedRound;
        private float roundTimeRemaining;
        private bool roundEnded;
        private float nextShot;
        private float yaw;
        private float pitch;
        private Vector2 touchLook;
        private float verticalVelocity;
        private bool firing;

        private Material concrete, darkMetal, sand, olive, blue, red, laneMat, black, rust, wood, skin, gear;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        private static void Bootstrap()
        {
            if (FindObjectOfType<WarPrototypeBootstrap>() == null)
                new GameObject("WarPrototypeBootstrap").AddComponent<WarPrototypeBootstrap>();
        }

        private void Start()
        {
            ConfigureEnvironment();
            CreateMaterials();
            BuildArena();
            BuildEnvironmentProps();
            BuildArenaDetails();
            BuildSunVisual();
            BuildPlayer();
            BuildTargets();
            BuildHud();
            BuildAudio();
            roundTimeRemaining = Mathf.Max(0f, roundDurationSeconds);
        }

        private void Update()
        {
            if (controller == null || playerCamera == null) return;
            if (!roundEnded && !unlimitedRound && roundDurationSeconds > 0f)
            {
                roundTimeRemaining = Mathf.Max(0f, roundTimeRemaining - Time.deltaTime);
                if (roundTimeRemaining <= 0f) EndRound();
            }
            UpdateLook();
            UpdateMovement();
            UpdateWeaponMotion();
            if (!roundEnded && (Input.GetMouseButton(0) || firing || MobileFireControl.IsHeld)) TryFire();
            // A tap anywhere on the mobile play area fires one shot; swipes remain look input.
            if (!roundEnded && Input.touchCount > 0)
            {
                for (int i = 0; i < Input.touchCount; i++)
                    if (Input.GetTouch(i).phase == TouchPhase.Began) TryFire();
            }
            if (Input.GetKeyDown(KeyCode.R)) Reload();
            if (Input.GetKeyDown(KeyCode.Escape)) Cursor.lockState = CursorLockMode.None;
            if (hudText != null)
                hudText.text = roundEnded
                    ? $"ROUND COMPLETE  |  BLUE {score} : 0 RED\n{(score >= eliminationsToWin ? "ELIMINATION LIMIT REACHED" : "TIME EXPIRED") }"
                    : $"QUIZ ROOMS WAR  |  BLUE {score} : 0 RED\n{(unlimitedRound ? "OPEN ROUND" : $"TIME {Mathf.CeilToInt(roundTimeRemaining)}s")}   TARGET {eliminationsToWin}\nHP {health:0}   AMMO {ammo}/{reserveAmmo}   R: RELOAD";
        }

        private void ConfigureEnvironment()
        {
            RenderSettings.ambientMode = UnityEngine.Rendering.AmbientMode.Trilight;
            RenderSettings.ambientSkyColor = new Color(.34f,.39f,.43f);
            RenderSettings.ambientEquatorColor = new Color(.24f,.25f,.23f);
            RenderSettings.ambientGroundColor = new Color(.12f,.12f,.11f);
            RenderSettings.fog = true;
            RenderSettings.fogColor = new Color(.48f,.51f,.52f);
            RenderSettings.fogMode = FogMode.Exponential;
            RenderSettings.fogDensity = .0008f;
            var sun = new GameObject("Prototype Sun").AddComponent<Light>();
            sun.type = LightType.Directional;
            sun.intensity = 1.15f;
            sun.color = new Color(1f,.94f,.82f);
            sun.transform.rotation = Quaternion.Euler(48f,-32f,0f);
            sun.shadows = LightShadows.Soft;
        }

        private void CreateMaterials()
        {
            concrete = Mat(new Color(.38f,.40f,.39f), .08f, .22f);
            darkMetal = Mat(new Color(.12f,.15f,.16f), .72f, .34f);
            sand = Mat(new Color(.48f,.43f,.32f), 0f, .12f);
            olive = Mat(new Color(.22f,.27f,.20f), .18f, .28f);
            blue = Mat(new Color(.10f,.34f,.62f), .12f, .3f);
            red = Mat(new Color(.62f,.16f,.13f), .1f, .3f);
            laneMat = Mat(new Color(.68f,.61f,.38f), 0f, .18f);
            black = Mat(new Color(.045f,.05f,.05f), .42f, .3f);
            rust = Mat(new Color(.28f,.16f,.10f), .62f, .26f);
            wood = Mat(new Color(.34f,.25f,.15f), 0f, .16f);
            skin = Mat(new Color(.48f,.34f,.25f), 0f, .2f);
            gear = Mat(new Color(.09f,.11f,.10f), .12f, .22f);

            // Small runtime tiling textures add surface breakup without external packages.
            ApplySurfaceTexture(concrete, CreateNoiseTexture(128, 0.78f, 1.18f, 0.22f, 31), 5f);
            ApplySurfaceTexture(darkMetal, CreateNoiseTexture(64, 0.88f, 1.08f, 0.08f, 57), 2f);
            ApplySurfaceTexture(sand, CreateNoiseTexture(128, 0.72f, 1.22f, 0.28f, 83), 4f);
            ApplySurfaceTexture(olive, CreateNoiseTexture(64, 0.84f, 1.12f, 0.12f, 109), 2f);
            ApplySurfaceTexture(rust, CreateNoiseTexture(64, 0.76f, 1.2f, 0.3f, 131), 2f);
            ApplySurfaceTexture(wood, CreateNoiseTexture(128, 0.72f, 1.16f, 0.18f, 151), 3f);
        }

        private Texture2D CreateNoiseTexture(int size, float low, float high, float grain, int seed)
        {
            var texture = new Texture2D(size, size, TextureFormat.RGB24, false);
            texture.name = "Generated Surface Detail";
            texture.wrapMode = TextureWrapMode.Repeat;
            texture.filterMode = FilterMode.Bilinear;
            var pixels = new Color[size * size];
            var random = new System.Random(seed);
            for (int y = 0; y < size; y++)
            for (int x = 0; x < size; x++)
            {
                float broad = Mathf.PerlinNoise(x * .055f + seed, y * .055f + seed);
                float fine = (float)random.NextDouble();
                float value = Mathf.Lerp(low, high, Mathf.Clamp01(broad * (1f - grain) + fine * grain));
                pixels[y * size + x] = new Color(value, value, value, 1f);
            }
            texture.SetPixels(pixels);
            texture.Apply(false, true);
            return texture;
        }

        private void ApplySurfaceTexture(Material material, Texture2D texture, float tiling)
        {
            if (material == null || texture == null) return;
            material.mainTexture = texture;
            material.mainTextureScale = new Vector2(tiling, tiling);
        }

        private Material Mat(Color c, float metallic = 0f, float smoothness = .25f)
        {
            // Load a serialized material asset so Unity retains its shader in
            // Android/IL2CPP builds instead of stripping a Shader.Find-only reference.
            Material template = Resources.Load<Material>("WarPrototype/RuntimeLit");
            if (template == null || template.shader == null)
                throw new System.InvalidOperationException(
                    "WarPrototype runtime material template is missing. " +
                    "Run Quiz Rooms War/Setup or Rebuild Prototype Scene before exporting.");

            var material = new Material(template);
            material.color = c;
            if (material.HasProperty("_Metallic")) material.SetFloat("_Metallic", metallic);
            if (material.HasProperty("_Smoothness")) material.SetFloat("_Smoothness", smoothness);
            return material;
        }

        private GameObject Cube(string n, Vector3 p, Vector3 scale, Material m)
        {
            var g = GameObject.CreatePrimitive(PrimitiveType.Cube);
            g.name = n; g.transform.position = p; g.transform.localScale = scale;
            var renderer = g.GetComponent<Renderer>();
            renderer.sharedMaterial = m;
            return g;
        }

        private void BuildArena()
        {
            // Keep the visual floor and the gameplay collision surface separate.
            // An explicit BoxCollider avoids relying on a generated primitive's
            // renderer/collider lifecycle during Android runtime scene startup.
            Cube("Arena Ground", new Vector3(0,-.35f,0), new Vector3(120,.7f,120), concrete);
            var collisionFloor = new GameObject("Arena Collision Floor");
            collisionFloor.transform.position = new Vector3(0,-.10f,0);
            var floorCollider = collisionFloor.AddComponent<BoxCollider>();
            floorCollider.size = new Vector3(120f,.2f,120f);
            floorCollider.isTrigger = false;
            // Three visible progression lanes per side. They are markings, not walls.
            for (int side = 0; side < 2; side++)
            {
                float z = side == 0 ? -27f : 27f;
                for (int i = -1; i <= 1; i++)
                    Cube("Lane marking", new Vector3(i*8f,.012f,z), new Vector3(.18f,.025f,42f), laneMat);
            }
            // Open centre engagement area is intentionally kept clear.
            for (int x = -1; x <= 1; x++)
            {
                Cube("Concrete cover", new Vector3(x*17f,1.0f,-5f), new Vector3(5f,2f,2f), concrete);
                Cube("Concrete cover", new Vector3(x*17f,1.0f,5f), new Vector3(5f,2f,2f), concrete);
            }
            for (int x = -1; x <= 1; x++)
            {
                Cube("Sandbag stack", new Vector3(x*10f,.65f,-37f), new Vector3(4f,1.3f,1.8f), sand);
                Cube("Sandbag stack", new Vector3(x*10f,.65f,37f), new Vector3(4f,1.3f,1.8f), sand);
            }
            // Four identical corner watchtower blockouts.
            for (int sx = -1; sx <= 1; sx += 2)
            for (int sz = -1; sz <= 1; sz += 2)
            {
                Vector3 b = new Vector3(sx*46f,0,sz*46f);
                // Four structural legs with diagonal bracing replace the single blockout column.
                for (int lx=-1; lx<=1; lx+=2)
                for (int lz=-1; lz<=1; lz+=2)
                {
                    Vector3 leg = new Vector3(lx*2.35f,5.5f,lz*2.35f);
                    Cube("Tower steel leg", b+leg, new Vector3(.28f,11f,.28f), darkMetal);
                }
                Cube("Watchtower platform", b + new Vector3(0,11.2f,0), new Vector3(6.2f,.5f,6.2f), olive);
                Cube("Watchtower roof", b + new Vector3(0,13.65f,0), new Vector3(6.6f,.3f,6.6f), darkMetal);
                for (int r=-1; r<=1; r+=2)
                {
                    Cube("Tower upper rail", b+new Vector3(r*2.75f,12.1f,0), new Vector3(.14f,1.35f,6f), darkMetal);
                    Cube("Tower upper rail", b+new Vector3(0,12.1f,r*2.75f), new Vector3(6f,1.35f,.14f), darkMetal);
                    Cube("Tower mid brace", b+new Vector3(r*1.55f,5.6f,0), new Vector3(.16f,8.5f,.16f), darkMetal);
                    Cube("Tower mid brace", b+new Vector3(0,5.6f,r*1.55f), new Vector3(.16f,8.5f,.16f), darkMetal);
                }
                // Fixed access ladder on the inward-facing side.
                float inward = -sz;
                Cube("Tower ladder left rail", b+new Vector3(-.65f,5.5f,inward*1.25f), new Vector3(.12f,10.8f,.12f), darkMetal);
                Cube("Tower ladder right rail", b+new Vector3(.65f,5.5f,inward*1.25f), new Vector3(.12f,10.8f,.12f), darkMetal);
                for (int rung=0;rung<18;rung++)
                    Cube("Tower ladder rung", b+new Vector3(0,.55f+rung*.58f,inward*1.25f), new Vector3(1.3f,.09f,.12f), darkMetal);
            }
            // Small storage sheds at the back of each team zone.
            Cube("Blue equipment shed", new Vector3(-28,2,-49), new Vector3(12,4,7), darkMetal);
            Cube("Red equipment shed", new Vector3(28,2,49), new Vector3(12,4,7), darkMetal);
            Cube("Blue team marker", new Vector3(0,2,-53), new Vector3(5,4,.5f), blue);
            Cube("Red team marker", new Vector3(0,2,53), new Vector3(5,4,.5f), red);
        }

        private void BuildEnvironmentProps()
        {
            // Weathered concrete barricades with visible top edge and reinforcement bands.
            for (int side = -1; side <= 1; side += 2)
            for (int row = 0; row < 2; row++)
            {
                float z = side * (18f + row * 13f);
                float x = row == 0 ? -29f : 29f;
                var barrier = Cube("Reinforced Concrete Barrier", new Vector3(x, .85f, z),
                    new Vector3(7.2f, 1.7f, 1.25f), concrete);
                barrier.transform.rotation = Quaternion.Euler(0, side * (row == 0 ? -8f : 8f), 0);
                Cube("Barrier top cap", new Vector3(x, 1.72f, z),
                    new Vector3(7.35f, .12f, 1.32f), sand);
                for (int bolt = -2; bolt <= 2; bolt++)
                    Cube("Barrier reinforcement plate", new Vector3(x + bolt * 1.25f, .82f, z - side * .64f),
                        new Vector3(.12f, 1.15f, .035f), darkMetal);
            }

            // Military supply crates and drums are kept near the outer lanes, away from the open centre.
            BuildSupplyCrate(new Vector3(-34f, .8f, -22f), 0f);
            BuildSupplyCrate(new Vector3(34f, .8f, 22f), 90f);
            BuildSupplyCrate(new Vector3(-34f, .8f, 22f), 12f);
            BuildSupplyCrate(new Vector3(34f, .8f, -22f), -12f);

            BuildDrum(new Vector3(-43f, .72f, -15f));
            BuildDrum(new Vector3(43f, .72f, 15f));
            BuildDrum(new Vector3(-43f, .72f, 15f));
            BuildDrum(new Vector3(43f, .72f, -15f));
        }

        private void BuildArenaDetails()
        {
            // Low perimeter control barriers define the playable footprint without
            // closing the arena or interrupting the three open progression lanes.
            for (int side = -1; side <= 1; side += 2)
            {
                for (int segment = -5; segment <= 5; segment++)
                {
                    if (segment == 0) continue; // leave a wide visual gate on each side
                    float z = segment * 10.2f;
                    Cube("Perimeter Jersey Barrier", new Vector3(side * 57.2f, .62f, z),
                        new Vector3(1.1f, 1.24f, 8.4f), concrete);
                    Cube("Perimeter Barrier Cap", new Vector3(side * 57.2f, 1.25f, z),
                        new Vector3(1.18f, .08f, 8.45f), sand);
                }
                for (int segment = -5; segment <= 5; segment++)
                {
                    if (segment == 0) continue;
                    float x = segment * 10.2f;
                    Cube("Perimeter Jersey Barrier", new Vector3(x, .62f, side * 57.2f),
                        new Vector3(8.4f, 1.24f, 1.1f), concrete);
                    Cube("Perimeter Barrier Cap", new Vector3(x, 1.25f, side * 57.2f),
                        new Vector3(8.45f, .08f, 1.18f), sand);
                }
            }

            // Broken asphalt service strips lead from the rear team areas toward
            // the central engagement zone, while the centre remains unobstructed.
            for (int side = -1; side <= 1; side += 2)
            {
                Cube("Team Service Road", new Vector3(0f, .012f, side * 39f),
                    new Vector3(22f, .035f, 5.2f), darkMetal);
                for (int dash = 0; dash < 5; dash++)
                    Cube("Road Centre Dash", new Vector3(0f, .038f, side * (31f + dash * 3.2f)),
                        new Vector3(.16f, .018f, 1.35f), laneMat);
            }

            // Small concrete firing positions sit outside the open centre line.
            BuildSandbagPosition(new Vector3(-39f, 0f, -5f), 0f);
            BuildSandbagPosition(new Vector3(39f, 0f, 5f), 180f);
            BuildSandbagPosition(new Vector3(-39f, 0f, 31f), 90f);
            BuildSandbagPosition(new Vector3(39f, 0f, -31f), -90f);

            // Four perimeter floodlights make the watchtower silhouettes legible.
            BuildFloodlight(new Vector3(-53f, 0f, 0f));
            BuildFloodlight(new Vector3(53f, 0f, 0f));
            BuildFloodlight(new Vector3(0f, 0f, -53f));
            BuildFloodlight(new Vector3(0f, 0f, 53f));

            // Ground service plates and drainage channels add scale cues to the
            // otherwise broad concrete surface without cluttering player sightlines.
            for (int side = -1; side <= 1; side += 2)
            for (int x = -2; x <= 2; x++)
            {
                float px = x * 8.5f;
                float pz = side * 13.5f;
                Cube("Ground Service Plate", new Vector3(px, .018f, pz),
                    new Vector3(1.15f, .035f, .72f), darkMetal);
                Cube("Drainage Channel", new Vector3(px + 2.1f, .012f, pz),
                    new Vector3(.16f, .025f, 2.8f), black);
            }

            // Team-zone pennants are visual orientation markers only.
            BuildTeamPennant(new Vector3(-12f, 0f, -48f), blue, "Blue Zone Pennant");
            BuildTeamPennant(new Vector3(12f, 0f, 48f), red, "Red Zone Pennant");
        }

        private void BuildSandbagPosition(Vector3 position, float yaw)
        {
            var root = new GameObject("Low Sandbag Firing Position");
            root.transform.position = position;
            root.transform.rotation = Quaternion.Euler(0f, yaw, 0f);
            for (int row = 0; row < 2; row++)
            for (int i = -2; i <= 2; i++)
            {
                Vector3 local = new Vector3(i * 1.05f, .38f + row * .38f, row * .62f);
                var bag = GameObject.CreatePrimitive(PrimitiveType.Sphere);
                bag.name = "Sandbag";
                bag.transform.SetParent(root.transform, false);
                bag.transform.localPosition = local;
                bag.transform.localScale = new Vector3(1.08f, .62f, .68f);
                bag.GetComponent<Renderer>().sharedMaterial = sand;
            }
        }

        private void BuildFloodlight(Vector3 position)
        {
            Cube("Floodlight Mast", position + Vector3.up * 5f,
                new Vector3(.22f, 10f, .22f), darkMetal);
            Cube("Floodlight Crossbar", position + Vector3.up * 10.05f,
                new Vector3(2.2f, .16f, .24f), darkMetal);
            for (int i = -1; i <= 1; i++)
            {
                var lamp = Cube("Floodlight Housing",
                    position + new Vector3(i * .72f, 9.72f, -.04f),
                    new Vector3(.48f, .34f, .18f), black);
                if (i == 0)
                {
                    var lightObject = new GameObject("Arena Floodlight");
                    lightObject.transform.position = lamp.transform.position + Vector3.down * .12f;
                    var light = lightObject.AddComponent<Light>();
                    light.type = LightType.Spot;
                    light.color = new Color(1f, .91f, .73f);
                    light.intensity = .7f;
                    light.range = 18f;
                    light.spotAngle = 58f;
                    light.shadows = LightShadows.None;
                    light.transform.rotation = Quaternion.Euler(48f, 0f, 0f);
                }
            }
        }

        private void BuildTeamPennant(Vector3 position, Material teamMaterial, string label)
        {
            Cube(label + " Pole", position + Vector3.up * 2.4f,
                new Vector3(.10f, 4.8f, .10f), darkMetal);
            Cube(label, position + new Vector3(.62f, 3.9f, 0f),
                new Vector3(1.2f, .72f, .06f), teamMaterial);
        }

        private void BuildSupplyCrate(Vector3 position, float yaw)
        {
            var root = new GameObject("Military Supply Crate");
            root.transform.position = position;
            root.transform.rotation = Quaternion.Euler(0, yaw, 0);
            CubeChild(root.transform, "Crate body", Vector3.zero, new Vector3(2.1f, 1.6f, 1.8f), wood);
            for (int x = -1; x <= 1; x += 2)
            for (int y = -1; y <= 1; y += 2)
                CubeChild(root.transform, "Metal corner bracket", new Vector3(x * .92f, y * .68f, -.92f),
                    new Vector3(.12f, .16f, .045f), darkMetal);
            for (int plank = -2; plank <= 2; plank++)
                CubeChild(root.transform, "Crate lid plank", new Vector3(plank * .39f, .83f, 0),
                    new Vector3(.36f, .06f, 1.82f), sand);
            CubeChild(root.transform, "Crate front latch", new Vector3(0, -.05f, -.94f),
                new Vector3(.28f, .24f, .08f), darkMetal);
        }

        private void BuildDrum(Vector3 position)
        {
            var drum = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            drum.name = "Ribbed Fuel Drum";
            drum.transform.position = position;
            drum.transform.localScale = new Vector3(1.05f, .72f, 1.05f);
            drum.GetComponent<Renderer>().sharedMaterial = rust;
            for (int band = -1; band <= 1; band++)
            {
                var ring = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
                ring.name = "Drum Reinforcement Ring";
                ring.transform.position = position + new Vector3(0, band * .34f, 0);
                ring.transform.localScale = new Vector3(1.09f, .045f, 1.09f);
                ring.GetComponent<Renderer>().sharedMaterial = darkMetal;
            }
            var cap = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            cap.name = "Drum Top Cap";
            cap.transform.position = position + Vector3.up * .73f;
            cap.transform.localScale = new Vector3(.72f, .025f, .72f);
            cap.GetComponent<Renderer>().sharedMaterial = darkMetal;
        }

        private void CubeChild(Transform parent, string objectName, Vector3 localPosition,
            Vector3 scale, Material material)
        {
            var part = Cube(objectName, parent.position + parent.rotation * localPosition, scale, material);
            part.transform.SetParent(parent, true);
            part.transform.localPosition = localPosition;
            part.transform.localRotation = Quaternion.identity;
        }


        private void BuildSunVisual()
        {
            // Visible low-poly sun disc complements the directional light.
            var sunDisc = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            sunDisc.name = "Visible Sun Disc";
            sunDisc.transform.position = new Vector3(38f, 62f, 92f);
            sunDisc.transform.localScale = Vector3.one * 8f;
            sunDisc.GetComponent<Renderer>().sharedMaterial = Mat(new Color(1f, .78f, .42f), 0f, .12f);
            Destroy(sunDisc.GetComponent<Collider>());
        }

        private void BuildPlayer()
        {
            var player = new GameObject("First Person Player");
            // The arena floor top is Y=0. Keep the CharacterController's
            // capsule bottom just above it so the first movement frame starts grounded.
            player.transform.position = new Vector3(0,.06f,-43);
            controller = player.AddComponent<CharacterController>();
            controller.height = 1.8f;
            controller.radius = .35f;
            controller.center = new Vector3(0,.9f,0);
            controller.skinWidth = .08f;
            controller.minMoveDistance = 0f;
            controller.stepOffset = .3f;
            controller.slopeLimit = 45f;
            controller.detectCollisions = true;
            verticalVelocity = -2f;
            playerCamera = new GameObject("FPS Camera").AddComponent<Camera>();
            playerCamera.transform.SetParent(player.transform);
            playerCamera.transform.localPosition = new Vector3(0,1.45f,0);
            playerCamera.fieldOfView = 82f;
            playerCamera.clearFlags = CameraClearFlags.SolidColor;
            playerCamera.backgroundColor = new Color(.34f, .58f, .78f, 1f);
            playerCamera.gameObject.AddComponent<AudioListener>();
            yaw = 0;
            Cursor.lockState = CursorLockMode.Locked;

            // Procedural low-poly assault rifle placeholder, positioned low to preserve view.
            Transform weapon = new GameObject("Assault Rifle Viewmodel").transform;
            weaponViewmodel = weapon;
            weapon.SetParent(playerCamera.transform, false);
            weapon.localPosition = new Vector3(.34f,-.30f,.62f);
            weaponRestPosition = weapon.localPosition;
            weapon.localRotation = Quaternion.Euler(0,0,0);
            Part(weapon,"Receiver",new Vector3(0,0,0),new Vector3(.16f,.16f,.62f),olive);
            Part(weapon,"Barrel",new Vector3(0,.015f,.48f),new Vector3(.055f,.055f,.55f),darkMetal);
            Part(weapon,"Handguard",new Vector3(0,0,.28f),new Vector3(.13f,.13f,.36f),black);
            Part(weapon,"Stock",new Vector3(0,-.015f,-.42f),new Vector3(.13f,.12f,.28f),olive);
            Part(weapon,"Magazine",new Vector3(0,-.19f,.04f),new Vector3(.11f,.27f,.16f),darkMetal);
            Part(weapon,"Sight Base",new Vector3(0,.105f,.02f),new Vector3(.09f,.035f,.2f),darkMetal);
            Part(weapon,"Optic Housing",new Vector3(0,.18f,.02f),new Vector3(.12f,.12f,.16f),black);
            Part(weapon,"Optic Lens",new Vector3(0,.18f,.105f),new Vector3(.085f,.085f,.012f),blue);
            Part(weapon,"Pistol Grip",new Vector3(0,-.16f,-.12f),new Vector3(.12f,.24f,.13f),black);
            Part(weapon,"Trigger Guard",new Vector3(0,-.13f,.13f),new Vector3(.1f,.035f,.16f),darkMetal);
            Part(weapon,"Front Sight",new Vector3(0,.105f,.62f),new Vector3(.045f,.1f,.045f),darkMetal);
            Part(weapon,"Top Picatinny Rail",new Vector3(0,.105f,.20f),new Vector3(.07f,.025f,.48f),darkMetal);
            Part(weapon,"Left Accessory Rail",new Vector3(-.075f,.005f,.29f),new Vector3(.025f,.055f,.27f),darkMetal);
            Part(weapon,"Right Accessory Rail",new Vector3(.075f,.005f,.29f),new Vector3(.025f,.055f,.27f),darkMetal);
            Part(weapon,"Gas Block",new Vector3(0,.045f,.53f),new Vector3(.095f,.09f,.09f),olive);
            Part(weapon,"Charging Handle",new Vector3(-.095f,.075f,-.02f),new Vector3(.07f,.035f,.12f),darkMetal);
            Part(weapon,"Magazine Base Plate",new Vector3(0,-.335f,.04f),new Vector3(.13f,.045f,.18f),black);
            Part(weapon,"Sling Mount",new Vector3(.09f,-.04f,-.31f),new Vector3(.035f,.07f,.08f),darkMetal);
            muzzleFlash = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            muzzleFlash.name = "Muzzle Flash";
            muzzleFlash.transform.SetParent(weapon,false);
            muzzleFlash.transform.localPosition = new Vector3(0,.015f,.78f);
            muzzleFlash.transform.localScale = Vector3.one*.13f;
            muzzleFlash.GetComponent<Renderer>().sharedMaterial = Mat(new Color(1f,.55f,.12f));
            Destroy(muzzleFlash.GetComponent<Collider>());
            muzzleFlash.SetActive(false);

            var lightObject = new GameObject("Muzzle Flash Light");
            lightObject.transform.SetParent(weapon, false);
            lightObject.transform.localPosition = new Vector3(0,.015f,.77f);
            muzzleLight = lightObject.AddComponent<Light>();
            muzzleLight.type = LightType.Point;
            muzzleLight.color = new Color(1f,.55f,.2f);
            muzzleLight.intensity = 2.2f;
            muzzleLight.range = 3.2f;
            muzzleLight.enabled = false;

            var smokeObject = new GameObject("Muzzle Smoke");
            smokeObject.transform.SetParent(weapon, false);
            smokeObject.transform.localPosition = new Vector3(0,.015f,.79f);
            muzzleSmoke = smokeObject.AddComponent<ParticleSystem>();
            var smokeMain = muzzleSmoke.main;
            smokeMain.duration = .45f;
            smokeMain.loop = false;
            smokeMain.playOnAwake = false;
            smokeMain.startLifetime = new ParticleSystem.MinMaxCurve(.18f,.42f);
            smokeMain.startSpeed = new ParticleSystem.MinMaxCurve(.18f,.55f);
            smokeMain.startSize = new ParticleSystem.MinMaxCurve(.025f,.065f);
            smokeMain.startColor = new Color(.48f,.48f,.44f,.28f);
            smokeMain.maxParticles = 8;
            var smokeEmission = muzzleSmoke.emission;
            smokeEmission.rateOverTime = 0;
            smokeEmission.SetBursts(new[] { new ParticleSystem.Burst(0f, 3) });
            var smokeShape = muzzleSmoke.shape;
            smokeShape.shapeType = ParticleSystemShapeType.Cone;
            smokeShape.angle = 18f;
            smokeShape.radius = .012f;
        }

        private void UpdateWeaponMotion()
        {
            if (weaponViewmodel == null) return;
            recoilKick = Mathf.Lerp(recoilKick, 0f, Time.deltaTime * 13f);
            weaponViewmodel.localPosition = weaponRestPosition + new Vector3(0f, recoilKick * .16f, -recoilKick);
            weaponViewmodel.localRotation = Quaternion.Euler(-recoilKick * 115f, 0f, 0f);
        }

        private void Part(Transform parent,string n,Vector3 p,Vector3 s,Material m)
        {
            var g=GameObject.CreatePrimitive(PrimitiveType.Cube);
            g.name=n; g.transform.SetParent(parent,false); g.transform.localPosition=p; g.transform.localScale=s;
            g.GetComponent<Renderer>().material=m; Destroy(g.GetComponent<Collider>());
        }

        private void BuildTargets()
        {
            // Two visible rows bring opponents into the player's initial sightline.
            for (int row = 0; row < 2; row++)
            for (int i = -1; i <= 1; i++)
            {
                var target=GameObject.CreatePrimitive(PrimitiveType.Capsule);
                target.name="Red Training Soldier";
                target.transform.position=new Vector3(i*10f,1.05f,8f + row*14f);
                target.transform.localScale=new Vector3(.85f,1.05f,.85f);
                target.GetComponent<Renderer>().enabled=false;
                target.AddComponent<TrainingTarget>();
                BuildSoldierVisual(target.transform, red);
                var bot = target.AddComponent<EnemyTrainingBot>();
                bot.Initialize(this, playerCamera.transform, target.transform.position, 1.8f);
            }
        }


        // Reusable modular soldier silhouette. Team identity is supplied as a material,
        // while uniform, armor and equipment remain independently replaceable.
        private void BuildSoldierVisual(Transform root, Material teamMaterial)
        {
            // Pivot hierarchy is intentionally separate from the visible meshes so
            // animation clips or a future Humanoid rig can replace the prototype motion.
            Transform torso = Bone(root, "Spine", new Vector3(0, -.02f, 0));
            Part(torso, "Combat Uniform Torso", Vector3.zero, new Vector3(.58f, .66f, .32f), olive);
            Part(torso, "Plate Carrier", new Vector3(0, .035f, -.19f), new Vector3(.48f, .54f, .12f), gear);
            Part(torso, "Team Identification Panel", new Vector3(0, .14f, -.258f), new Vector3(.25f, .12f, .025f), teamMaterial);
            Part(torso, "Belt", new Vector3(0, -.37f, -.015f), new Vector3(.55f, .11f, .35f), gear);
            for (int pouch = -1; pouch <= 1; pouch++)
                Part(torso, "Utility Pouch", new Vector3(pouch * .17f, -.20f, -.275f), new Vector3(.13f, .16f, .09f), sand);
            Part(torso, "Backpack", new Vector3(0, .06f, .22f), new Vector3(.42f, .48f, .19f), olive);

            Transform leftArm = Bone(torso, "UpperArm_L", new Vector3(-.37f, .19f, 0));
            Part(leftArm, "Left Shoulder", Vector3.zero, new Vector3(.24f, .25f, .29f), olive);
            Part(leftArm, "Left Sleeve", new Vector3(-.02f, -.22f, -.015f), new Vector3(.19f, .43f, .22f), olive);
            Part(leftArm, "Left Glove", new Vector3(-.02f, -.48f, -.025f), new Vector3(.16f, .14f, .18f), black);

            Transform rightArm = Bone(torso, "UpperArm_R", new Vector3(.37f, .19f, 0));
            Part(rightArm, "Right Shoulder", Vector3.zero, new Vector3(.24f, .25f, .29f), olive);
            Part(rightArm, "Right Sleeve", new Vector3(.02f, -.22f, -.015f), new Vector3(.19f, .43f, .22f), olive);
            Part(rightArm, "Right Glove", new Vector3(.02f, -.48f, -.025f), new Vector3(.16f, .14f, .18f), black);

            Transform leftLeg = Bone(root, "UpperLeg_L", new Vector3(-.16f, -.39f, 0));
            Part(leftLeg, "Left Trouser Leg", new Vector3(0, -.28f, 0), new Vector3(.23f, .55f, .27f), olive);
            Part(leftLeg, "Left Boot", new Vector3(0, -.59f, -.07f), new Vector3(.25f, .16f, .38f), black);
            Transform rightLeg = Bone(root, "UpperLeg_R", new Vector3(.16f, -.39f, 0));
            Part(rightLeg, "Right Trouser Leg", new Vector3(0, -.28f, 0), new Vector3(.23f, .55f, .27f), olive);
            Part(rightLeg, "Right Boot", new Vector3(0, -.59f, -.07f), new Vector3(.25f, .16f, .38f), black);

            Transform headBone = Bone(torso, "Head", new Vector3(0, .50f, 0));
            var head = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            head.name = "Soldier Head";
            head.transform.SetParent(headBone, false);
            head.transform.localScale = new Vector3(.27f, .31f, .25f);
            head.GetComponent<Renderer>().sharedMaterial = skin;
            Destroy(head.GetComponent<Collider>());

            var helmet = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            helmet.name = "Modular Combat Helmet";
            helmet.transform.SetParent(headBone, false);
            helmet.transform.localPosition = new Vector3(0, .16f, .005f);
            helmet.transform.localScale = new Vector3(.32f, .22f, .30f);
            helmet.GetComponent<Renderer>().sharedMaterial = olive;
            Destroy(helmet.GetComponent<Collider>());
            Part(headBone, "Helmet Front Mount", new Vector3(0, .15f, -.15f), new Vector3(.10f, .07f, .045f), darkMetal);
            Part(headBone, "Helmet Side Rail Left", new Vector3(-.16f, .12f, 0), new Vector3(.035f, .08f, .16f), darkMetal);
            Part(headBone, "Helmet Side Rail Right", new Vector3(.16f, .12f, 0), new Vector3(.035f, .08f, .16f), darkMetal);

            Transform weaponSocket = Bone(rightArm, "WeaponSocket_R", new Vector3(.02f, -.48f, -.12f));
            Transform backSocket = Bone(torso, "BackEquipmentSocket", new Vector3(0, .05f, .34f));
            Transform helmetSocket = Bone(headBone, "HelmetAccessorySocket", new Vector3(0, .18f, -.17f));
            Transform chestSocket = Bone(torso, "ChestAccessorySocket", new Vector3(0, .12f, -.30f));
            Transform leftShoulderSocket = Bone(leftArm, "LeftShoulderAccessorySocket", new Vector3(-.03f, .02f, -.14f));
            Transform rightShoulderSocket = Bone(rightArm, "RightShoulderAccessorySocket", new Vector3(.03f, .02f, -.14f));
            Transform beltSocket = Bone(torso, "BeltAccessorySocket", new Vector3(0, -.39f, -.20f));

            var rig = root.gameObject.AddComponent<SoldierAttachmentRig>();
            rig.Initialize(torso, leftArm, rightArm, leftLeg, rightLeg, headBone,
                weaponSocket, backSocket, helmetSocket, chestSocket,
                leftShoulderSocket, rightShoulderSocket, beltSocket);
        }

        private Transform Bone(Transform parent, string boneName, Vector3 localPosition)
        {
            var bone = new GameObject(boneName).transform;
            bone.SetParent(parent, false);
            bone.localPosition = localPosition;
            bone.localRotation = Quaternion.identity;
            return bone;
        }

        private void BuildHud()
        {
            var canvasObject=new GameObject("Mobile HUD");
            var canvas=canvasObject.AddComponent<Canvas>(); canvas.renderMode=RenderMode.ScreenSpaceOverlay;
            canvasObject.AddComponent<CanvasScaler>().uiScaleMode=CanvasScaler.ScaleMode.ScaleWithScreenSize;
            canvasObject.AddComponent<GraphicRaycaster>();
            var eventSystem = new GameObject("EventSystem");
            eventSystem.AddComponent<EventSystem>();
            eventSystem.AddComponent<StandaloneInputModule>();
            hudText=MakeText(canvas.transform,"Status",new Vector2(.02f,.91f),new Vector2(.6f,.99f),18,Color.white);
            MakeText(canvas.transform,"Crosshair",new Vector2(.48f,.47f),new Vector2(.52f,.53f),26,Color.white).text="+";
            var fire=MakeButton(canvas.transform,"FIRE",new Vector2(.82f,.08f),new Vector2(.98f,.27f));
            fire.gameObject.AddComponent<MobileFireControl>();
            fire.onClick.AddListener(()=>TryFire());
            var reload=MakeButton(canvas.transform,"RELOAD",new Vector2(.68f,.08f),new Vector2(.81f,.19f));
            reload.onClick.AddListener(Reload);
            var stickBase = MakeButton(canvas.transform,"",new Vector2(.035f,.08f),new Vector2(.22f,.30f));
            stickBase.GetComponent<Image>().color = new Color(.08f,.12f,.12f,.48f);
            var stick = stickBase.gameObject.AddComponent<MobileJoystickControl>();
            stick.Configure(stickBase.GetComponent<RectTransform>());
            MakeText(canvas.transform,"Controls",new Vector2(.24f,.015f),new Vector2(.66f,.075f),12,Color.white).text="WASD / LEFT STICK: MOVE     MOUSE / RIGHT SWIPE: LOOK";
        }

        private Text MakeText(Transform parent,string n,Vector2 min,Vector2 max,int size,Color color)
        {
            var go=new GameObject(n); go.transform.SetParent(parent,false);
            var rt=go.AddComponent<RectTransform>(); rt.anchorMin=min; rt.anchorMax=max; rt.offsetMin=Vector2.zero; rt.offsetMax=Vector2.zero;
            var t=go.AddComponent<Text>();
            t.font=Resources.GetBuiltinResource<Font>("Arial.ttf");
            if (t.font == null) t.font=Resources.GetBuiltinResource<Font>("LegacyRuntime.ttf");
            t.fontSize=size; t.color=color; t.alignment=TextAnchor.MiddleCenter; return t;
        }

        private Button MakeButton(Transform parent,string label,Vector2 min,Vector2 max)
        {
            var go=new GameObject(label+" Button"); go.transform.SetParent(parent,false);
            var rt=go.AddComponent<RectTransform>(); rt.anchorMin=min; rt.anchorMax=max; rt.offsetMin=Vector2.zero; rt.offsetMax=Vector2.zero;
            var image=go.AddComponent<Image>(); image.color=new Color(.12f,.18f,.16f,.78f);
            var button=go.AddComponent<Button>();
            var text=MakeText(go.transform,"Label",Vector2.zero,Vector2.one,18,Color.white); text.text=label;
            return button;
        }

        private void BuildAudio()
        {
            audioSource=gameObject.AddComponent<AudioSource>();
            audioSource.playOnAwake=false; audioSource.spatialBlend=0f;
            int count=11025; float[] samples=new float[count];
            System.Random rng=new System.Random(12);
            for(int i=0;i<count;i++)
            {
                float envelope=Mathf.Exp(-i/(count*.12f));
                samples[i]=((float)rng.NextDouble()*2f-1f)*envelope*.32f;
            }
            var clip=AudioClip.Create("Prototype Synthesized Gunshot",count,1,11025,false);
            clip.SetData(samples,0); audioSource.clip=clip;
        }

        private void UpdateLook()
        {
            if (Input.GetMouseButton(1) || Cursor.lockState==CursorLockMode.Locked)
            {
                yaw += Input.GetAxis("Mouse X")*2.2f;
                pitch -= Input.GetAxis("Mouse Y")*2.0f;
            }
            // Right-side swipes control the camera; the left side is reserved for movement.
            for (int i = 0; i < Input.touchCount; i++)
            {
                Touch t = Input.GetTouch(i);
                if (t.position.x > Screen.width * .30f && t.phase == TouchPhase.Moved)
                {
                    yaw += t.deltaPosition.x * .12f;
                    pitch -= t.deltaPosition.y * .12f;
                }
            }
            pitch=Mathf.Clamp(pitch,-65,65);
            controller.transform.rotation=Quaternion.Euler(0,yaw,0);
            playerCamera.transform.localRotation=Quaternion.Euler(pitch,0,0);
        }

        private void UpdateMovement()
        {
            // Last-resort recovery for devices/builds where the initial physics
            // contact is missed: never allow the local player to fall endlessly
            // below the arena. Re-enable the controller around the teleport.
            if (controller.transform.position.y < -2f)
            {
                Vector3 safePosition = new Vector3(
                    Mathf.Clamp(controller.transform.position.x, -54f, 54f),
                    1.0f,
                    Mathf.Clamp(controller.transform.position.z, -54f, 54f));
                controller.enabled = false;
                controller.transform.position = safePosition;
                controller.enabled = true;
                verticalVelocity = -2f;
            }

            float x = Input.GetAxisRaw("Horizontal") + MobileJoystickControl.Axis.x;
            float z = Input.GetAxisRaw("Vertical") + MobileJoystickControl.Axis.y;
            x = Mathf.Clamp(x, -1f, 1f);
            z = Mathf.Clamp(z, -1f, 1f);

            Vector3 horizontal = controller.transform.right * x +
                controller.transform.forward * z;
            horizontal = Vector3.ClampMagnitude(horizontal, 1f) * 5f;

            // Use accumulated gravity and a small grounded downward bias instead
            // of a fixed per-frame displacement. This keeps the capsule settled
            // against the runtime-generated arena collider on mobile devices.
            if (controller.isGrounded && verticalVelocity < 0f)
                verticalVelocity = -2f;
            else
                verticalVelocity -= 20f * Time.deltaTime;

            Vector3 velocity = horizontal + Vector3.up * verticalVelocity;
            CollisionFlags flags = controller.Move(velocity * Time.deltaTime);
            if ((flags & CollisionFlags.Below) != 0 && verticalVelocity < 0f)
                verticalVelocity = -2f;
        }

        private void TryFire()
        {
            if(Time.time<nextShot || ammo<=0) return;
            nextShot=Time.time+.105f; ammo--;
            recoilKick = Mathf.Min(.095f, recoilKick + .052f);
            if(audioSource!=null) audioSource.Play();
            if(muzzleFlash!=null) StartCoroutine(Flash());
            if(muzzleSmoke!=null) muzzleSmoke.Emit(3);
            if(Physics.Raycast(playerCamera.transform.position,playerCamera.transform.forward,out RaycastHit hit,90f))
            {
                var target=hit.collider.GetComponent<TrainingTarget>();
                if(target!=null) RegisterElimination(target);
                var fx=GameObject.CreatePrimitive(PrimitiveType.Sphere);
                fx.name="Bullet Impact"; fx.transform.position=hit.point; fx.transform.localScale=Vector3.one*.12f;
                fx.GetComponent<Renderer>().material=laneMat; Destroy(fx.GetComponent<Collider>()); Destroy(fx,1.2f);
                SpawnImpactDust(hit.point, hit.normal);
            }
        }

        private void RegisterElimination(TrainingTarget target)
        {
            if (target == null || roundEnded) return;
            score++;
            GameObject targetObject = target.gameObject;
            targetObject.SetActive(false);
            if (score >= Mathf.Max(1, eliminationsToWin)) { EndRound(); return; }
            StartCoroutine(RespawnTrainingTarget(targetObject, 2.25f));
        }

        private IEnumerator RespawnTrainingTarget(GameObject target, float delay)
        {
            yield return new WaitForSeconds(delay);
            if (!roundEnded && target != null) target.SetActive(true);
        }

        public void ApplyEnemyDamage(float amount)
        {
            if (roundEnded) return;
            health = Mathf.Max(0f, health - Mathf.Max(0f, amount));
            if (health <= 0f) EndRound();
        }

        private void EndRound()
        {
            roundEnded = true;
            firing = false;
            MobileFireControl.ClearHeld();
        }

        public void ConfigureRound(int eliminationLimit, float durationSeconds, bool openEnded)
        {
            eliminationsToWin = Mathf.Max(1, eliminationLimit);
            roundDurationSeconds = Mathf.Max(0f, durationSeconds);
            unlimitedRound = openEnded;
            roundTimeRemaining = roundDurationSeconds;
            roundEnded = false;
        }

        private void SpawnImpactDust(Vector3 point, Vector3 normal)
        {
            var dust = new GameObject("Impact Dust");
            dust.transform.position = point + normal * .025f;
            var particles = dust.AddComponent<ParticleSystem>();
            var main = particles.main;
            main.duration = .22f;
            main.startLifetime = new ParticleSystem.MinMaxCurve(.12f, .28f);
            main.startSpeed = new ParticleSystem.MinMaxCurve(.35f, 1.1f);
            main.startSize = new ParticleSystem.MinMaxCurve(.025f, .07f);
            main.startColor = new Color(.62f,.57f,.46f,.72f);
            main.maxParticles = 10;
            main.simulationSpace = ParticleSystemSimulationSpace.World;
            var emission = particles.emission;
            emission.rateOverTime = 0;
            emission.SetBursts(new[] { new ParticleSystem.Burst(0f, 7) });
            var shape = particles.shape;
            shape.shapeType = ParticleSystemShapeType.Cone;
            shape.angle = 22f;
            shape.radius = .025f;
            particles.Play();
            Destroy(dust, .65f);
        }

        private IEnumerator Flash()
        {
            muzzleFlash.SetActive(true);
            if (muzzleLight != null) muzzleLight.enabled = true;
            yield return new WaitForSeconds(.045f);
            muzzleFlash.SetActive(false);
            if (muzzleLight != null) muzzleLight.enabled = false;
        }

        private void Reload()
        {
            if(ammo>=30 || reserveAmmo<=0) return;
            int needed=30-ammo; int load=Mathf.Min(needed,reserveAmmo);
            ammo+=load; reserveAmmo-=load;
        }
    }

    public class SoldierAttachmentRig : MonoBehaviour
    {
        public Transform Spine { get; private set; }
        public Transform UpperArmLeft { get; private set; }
        public Transform UpperArmRight { get; private set; }
        public Transform UpperLegLeft { get; private set; }
        public Transform UpperLegRight { get; private set; }
        public Transform Head { get; private set; }
        public Transform WeaponSocket { get; private set; }
        public Transform BackSocket { get; private set; }
        public Transform HelmetSocket { get; private set; }
        public Transform ChestSocket { get; private set; }
        public Transform LeftShoulderSocket { get; private set; }
        public Transform RightShoulderSocket { get; private set; }
        public Transform BeltSocket { get; private set; }

        private Quaternion leftArmRest, rightArmRest, leftLegRest, rightLegRest, spineRest, headRest;
        private bool poseReady;

        public void Initialize(Transform spine, Transform armLeft, Transform armRight,
            Transform legLeft, Transform legRight, Transform head, Transform weapon,
            Transform back, Transform helmet, Transform chest,
            Transform shoulderLeft, Transform shoulderRight, Transform belt)
        {
            Spine = spine; UpperArmLeft = armLeft; UpperArmRight = armRight;
            UpperLegLeft = legLeft; UpperLegRight = legRight; Head = head;
            WeaponSocket = weapon; BackSocket = back; HelmetSocket = helmet; ChestSocket = chest;
            LeftShoulderSocket = shoulderLeft; RightShoulderSocket = shoulderRight; BeltSocket = belt;
            CacheRestPose();
        }

        private void CacheRestPose()
        {
            if (Spine == null) return;
            leftArmRest = UpperArmLeft.localRotation;
            rightArmRest = UpperArmRight.localRotation;
            leftLegRest = UpperLegLeft.localRotation;
            rightLegRest = UpperLegRight.localRotation;
            spineRest = Spine.localRotation;
            headRest = Head.localRotation;
            poseReady = true;
        }

        // Visual-only pose controls. They do not change the player's movement or hit logic.
        public void SetWeaponReadyPose(float blend)
        {
            if (!poseReady) return;
            blend = Mathf.Clamp01(blend);
            UpperArmRight.localRotation = Quaternion.Slerp(rightArmRest,
                rightArmRest * Quaternion.Euler(-48f, 0f, 8f), blend);
            UpperArmLeft.localRotation = Quaternion.Slerp(leftArmRest,
                leftArmRest * Quaternion.Euler(-38f, 0f, -10f), blend);
            Spine.localRotation = Quaternion.Slerp(spineRest,
                spineRest * Quaternion.Euler(-5f, 0f, 0f), blend);
        }

        public void SetLocomotionPose(float cycle, float amount)
        {
            if (!poseReady) return;
            float swing = Mathf.Sin(cycle * Mathf.PI * 2f) * Mathf.Clamp01(amount);
            UpperArmLeft.localRotation = leftArmRest * Quaternion.Euler(swing * 28f, 0f, 0f);
            UpperArmRight.localRotation = rightArmRest * Quaternion.Euler(-swing * 28f, 0f, 0f);
            UpperLegLeft.localRotation = leftLegRest * Quaternion.Euler(-swing * 34f, 0f, 0f);
            UpperLegRight.localRotation = rightLegRest * Quaternion.Euler(swing * 34f, 0f, 0f);
            Spine.localRotation = spineRest * Quaternion.Euler(0f, 0f, Mathf.Abs(swing) * 2f);
        }

        public void ResetPose()
        {
            if (!poseReady) return;
            UpperArmLeft.localRotation = leftArmRest;
            UpperArmRight.localRotation = rightArmRest;
            UpperLegLeft.localRotation = leftLegRest;
            UpperLegRight.localRotation = rightLegRest;
            Spine.localRotation = spineRest;
            Head.localRotation = headRest;
        }

        // Attach instantiated cosmetic/equipment prefabs by stable slot name.
        public bool AttachToSlot(string slot, Transform item)
        {
            if (item == null) return false;
            Transform socket = null;
            switch (slot)
            {
                case "weapon": socket = WeaponSocket; break;
                case "back": socket = BackSocket; break;
                case "helmet": socket = HelmetSocket; break;
                case "chest": socket = ChestSocket; break;
                case "shoulder_left": socket = LeftShoulderSocket; break;
                case "shoulder_right": socket = RightShoulderSocket; break;
                case "belt": socket = BeltSocket; break;
            }
            if (socket == null) return false;
            item.SetParent(socket, false);
            item.localPosition = Vector3.zero;
            item.localRotation = Quaternion.identity;
            return true;
        }
    }

    public class TrainingTarget : MonoBehaviour { }

    // Lightweight lane-bound opponent for the local vertical slice.
    // It never crosses its assigned lane or changes the arena/player movement rules.
    public class EnemyTrainingBot : MonoBehaviour
    {
        private WarPrototypeBootstrap match;
        private Transform player;
        private Vector3 homePosition;
        private float laneHalfWidth;
        private float phase;
        private float nextAttack;

        public void Initialize(WarPrototypeBootstrap owner, Transform playerTransform,
            Vector3 spawnPosition, float patrolHalfWidth)
        {
            match = owner;
            player = playerTransform;
            homePosition = spawnPosition;
            laneHalfWidth = Mathf.Max(0f, patrolHalfWidth);
            phase = UnityEngine.Random.Range(0f, Mathf.PI * 2f);
            nextAttack = Time.time + UnityEngine.Random.Range(.8f, 1.8f);
        }

        private void Update()
        {
            if (match == null || player == null) return;
            phase += Time.deltaTime * 0.75f;
            Vector3 position = homePosition;
            position.x += Mathf.Sin(phase) * laneHalfWidth;
            transform.position = Vector3.Lerp(transform.position, position, Time.deltaTime * 2.5f);

            Vector3 toPlayer = player.position - transform.position;
            Vector3 flatDirection = Vector3.ProjectOnPlane(toPlayer, Vector3.up);
            if (flatDirection.sqrMagnitude > .01f)
                transform.rotation = Quaternion.Slerp(transform.rotation,
                    Quaternion.LookRotation(flatDirection), Time.deltaTime * 4f);

            if (Time.time >= nextAttack && toPlayer.magnitude <= 34f &&
                Vector3.Dot(transform.forward, flatDirection.normalized) > .88f)
            {
                nextAttack = Time.time + 2.4f;
                TryAttackPlayer();
            }
        }

        private void TryAttackPlayer()
        {
            Vector3 origin = transform.position + Vector3.up * .55f;
            Vector3 destination = player.position + Vector3.up * 1.35f;
            Vector3 direction = destination - origin;
            float distance = direction.magnitude;
            if (distance <= .01f) return;

            RaycastHit[] hits = Physics.RaycastAll(origin, direction.normalized, distance + .2f);
            System.Array.Sort(hits, (a, b) => a.distance.CompareTo(b.distance));
            for (int i = 0; i < hits.Length; i++)
            {
                if (hits[i].transform == transform || hits[i].transform.IsChildOf(transform))
                    continue;
                CharacterController playerController = hits[i].collider.GetComponent<CharacterController>();
                if (playerController != null)
                    match.ApplyEnemyDamage(8f);
                break;
            }
        }
    }
}

namespace QuizRooms.WarPrototype
{
    public class MobileJoystickControl : MonoBehaviour, IPointerDownHandler, IDragHandler, IPointerUpHandler
    {
        public static Vector2 Axis { get; private set; }
        private RectTransform rect;
        private RectTransform knob;
        private const float Radius = 62f;

        public void Configure(RectTransform root)
        {
            rect = root;
            var go = new GameObject("Joystick Knob");
            go.transform.SetParent(transform, false);
            knob = go.AddComponent<RectTransform>();
            knob.anchorMin = knob.anchorMax = new Vector2(.5f,.5f);
            knob.sizeDelta = new Vector2(58,58);
            var image = go.AddComponent<Image>();
            image.color = new Color(.72f,.76f,.72f,.62f);
            knob.anchoredPosition = Vector2.zero;
        }

        public void OnPointerDown(PointerEventData eventData) => OnDrag(eventData);

        public void OnDrag(PointerEventData eventData)
        {
            if (rect == null || knob == null) return;
            Vector2 local;
            RectTransformUtility.ScreenPointToLocalPointInRectangle(rect,eventData.position,eventData.pressEventCamera,out local);
            float radius = Mathf.Min(rect.rect.width, rect.rect.height) * .42f;
            Vector2 delta = Vector2.ClampMagnitude(local, radius);
            knob.anchoredPosition = delta;
            Axis = radius > 0f ? delta / radius : Vector2.zero;
        }

        public void OnPointerUp(PointerEventData eventData)
        {
            Axis = Vector2.zero;
            if (knob != null) knob.anchoredPosition = Vector2.zero;
        }
    }

    public class MobileFireControl : MonoBehaviour, IPointerDownHandler, IPointerUpHandler
    {
        public static bool IsHeld { get; private set; }
        public void OnPointerDown(PointerEventData eventData) => IsHeld = true;
        public void OnPointerUp(PointerEventData eventData) => IsHeld = false;
        public static void ClearHeld() => IsHeld = false;
        private void OnDisable() => IsHeld = false;
    }
}
