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
        private Text hudText;
        private float health = 100f;
        private int ammo = 30;
        private int reserveAmmo = 90;
        private int score = 0;
        private float nextShot;
        private float yaw;
        private float pitch;
        private Vector2 touchLook;
        private bool firing;

        private Material concrete, darkMetal, sand, olive, blue, red, laneMat, black;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        private static void Bootstrap()
        {
            if (FindObjectOfType<WarPrototypeBootstrap>() == null)
                new GameObject("WarPrototypeBootstrap").AddComponent<WarPrototypeBootstrap>();
        }

        private void Start()
        {
            CreateMaterials();
            BuildArena();
            BuildPlayer();
            BuildTargets();
            BuildHud();
            BuildAudio();
        }

        private void Update()
        {
            if (controller == null || playerCamera == null) return;
            UpdateLook();
            UpdateMovement();
            if (Input.GetMouseButton(0) || firing || MobileFireControl.IsHeld) TryFire();
            if (Input.GetKeyDown(KeyCode.R)) Reload();
            if (Input.GetKeyDown(KeyCode.Escape)) Cursor.lockState = CursorLockMode.None;
            if (hudText != null)
                hudText.text = $"QUIZ ROOMS WAR   |   BLUE  {score} : 0  RED\nHP {health:0}     AMMO {ammo}/{reserveAmmo}     R: RELOAD";
        }

        private void CreateMaterials()
        {
            concrete = Mat(new Color(.38f,.40f,.39f));
            darkMetal = Mat(new Color(.12f,.15f,.16f));
            sand = Mat(new Color(.48f,.43f,.32f));
            olive = Mat(new Color(.22f,.27f,.20f));
            blue = Mat(new Color(.10f,.34f,.62f));
            red = Mat(new Color(.62f,.16f,.13f));
            laneMat = Mat(new Color(.68f,.61f,.38f));
            black = Mat(new Color(.045f,.05f,.05f));
        }

        private Material Mat(Color c)
        {
            Shader s = Shader.Find("Universal Render Pipeline/Lit");
            if (s == null) s = Shader.Find("Standard");
            var m = new Material(s); m.color = c; return m;
        }

        private GameObject Cube(string n, Vector3 p, Vector3 scale, Material m)
        {
            var g = GameObject.CreatePrimitive(PrimitiveType.Cube);
            g.name = n; g.transform.position = p; g.transform.localScale = scale;
            g.GetComponent<Renderer>().material = m; return g;
        }

        private void BuildArena()
        {
            Cube("Arena Ground", new Vector3(0,-.35f,0), new Vector3(120,.7f,120), concrete);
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
                Cube("Watchtower legs", b + new Vector3(0,5.5f,0), new Vector3(2.2f,11f,2.2f), darkMetal);
                Cube("Watchtower platform", b + new Vector3(0,11.2f,0), new Vector3(6f,.5f,6f), olive);
                Cube("Watchtower roof", b + new Vector3(0,13.4f,0), new Vector3(6.4f,.35f,6.4f), darkMetal);
                for (int r=-1; r<=1; r+=2)
                {
                    Cube("Tower rail", b+new Vector3(r*2.7f,12.1f,0), new Vector3(.15f,1.4f,6f), darkMetal);
                    Cube("Tower rail", b+new Vector3(0,12.1f,r*2.7f), new Vector3(6f,1.4f,.15f), darkMetal);
                }
            }
            // Small storage sheds at the back of each team zone.
            Cube("Blue equipment shed", new Vector3(-28,2,-49), new Vector3(12,4,7), darkMetal);
            Cube("Red equipment shed", new Vector3(28,2,49), new Vector3(12,4,7), darkMetal);
            Cube("Blue team marker", new Vector3(0,2,-53), new Vector3(5,4,.5f), blue);
            Cube("Red team marker", new Vector3(0,2,53), new Vector3(5,4,.5f), red);
        }

        private void BuildPlayer()
        {
            var player = new GameObject("First Person Player");
            player.transform.position = new Vector3(0,1,-43);
            controller = player.AddComponent<CharacterController>();
            controller.height = 1.8f; controller.radius = .35f; controller.center = new Vector3(0,.9f,0);
            playerCamera = new GameObject("FPS Camera").AddComponent<Camera>();
            playerCamera.transform.SetParent(player.transform);
            playerCamera.transform.localPosition = new Vector3(0,1.45f,0);
            playerCamera.fieldOfView = 82f;
            playerCamera.gameObject.AddComponent<AudioListener>();
            yaw = 0;
            Cursor.lockState = CursorLockMode.Locked;

            // Procedural low-poly assault rifle placeholder, positioned low to preserve view.
            Transform weapon = new GameObject("Assault Rifle Viewmodel").transform;
            weapon.SetParent(playerCamera.transform, false);
            weapon.localPosition = new Vector3(.34f,-.30f,.62f);
            weapon.localRotation = Quaternion.Euler(0,0,0);
            Part(weapon,"Receiver",new Vector3(0,0,0),new Vector3(.16f,.16f,.62f),olive);
            Part(weapon,"Barrel",new Vector3(0,.015f,.48f),new Vector3(.055f,.055f,.55f),darkMetal);
            Part(weapon,"Handguard",new Vector3(0,0,.28f),new Vector3(.13f,.13f,.36f),black);
            Part(weapon,"Stock",new Vector3(0,-.015f,-.42f),new Vector3(.13f,.12f,.28f),olive);
            Part(weapon,"Magazine",new Vector3(0,-.19f,.04f),new Vector3(.11f,.27f,.16f),darkMetal);
            Part(weapon,"Sight",new Vector3(0,.13f,.02f),new Vector3(.08f,.08f,.16f),black);
            muzzleFlash = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            muzzleFlash.name = "Muzzle Flash";
            muzzleFlash.transform.SetParent(weapon,false);
            muzzleFlash.transform.localPosition = new Vector3(0,.015f,.78f);
            muzzleFlash.transform.localScale = Vector3.one*.13f;
            muzzleFlash.GetComponent<Renderer>().material = Mat(new Color(1f,.55f,.12f));
            Destroy(muzzleFlash.GetComponent<Collider>());
            muzzleFlash.SetActive(false);
        }

        private void Part(Transform parent,string n,Vector3 p,Vector3 s,Material m)
        {
            var g=GameObject.CreatePrimitive(PrimitiveType.Cube);
            g.name=n; g.transform.SetParent(parent,false); g.transform.localPosition=p; g.transform.localScale=s;
            g.GetComponent<Renderer>().material=m; Destroy(g.GetComponent<Collider>());
        }

        private void BuildTargets()
        {
            for(int i=-1;i<=1;i++)
            {
                var target=GameObject.CreatePrimitive(PrimitiveType.Capsule);
                target.name="Red Training Target";
                target.transform.position=new Vector3(i*7f,1.05f,22f);
                target.transform.localScale=new Vector3(.85f,1.05f,.85f);
                target.GetComponent<Renderer>().material=red;
                target.AddComponent<TrainingTarget>();
            }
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
            var t=go.AddComponent<Text>(); t.font=Resources.GetBuiltinResource<Font>("Arial.ttf"); t.fontSize=size; t.color=color; t.alignment=TextAnchor.MiddleCenter; return t;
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
            if(Input.touchCount>0)
            {
                Touch t=Input.GetTouch(0);
                if(t.phase==TouchPhase.Moved && t.position.x<Screen.width*.72f)
                {
                    yaw += t.deltaPosition.x*.12f;
                    pitch -= t.deltaPosition.y*.12f;
                }
            }
            pitch=Mathf.Clamp(pitch,-65,65);
            controller.transform.rotation=Quaternion.Euler(0,yaw,0);
            playerCamera.transform.localRotation=Quaternion.Euler(pitch,0,0);
        }

        private void UpdateMovement()
        {
            float x=Input.GetAxisRaw("Horizontal") + MobileJoystickControl.Axis.x;
            float z=Input.GetAxisRaw("Vertical") + MobileJoystickControl.Axis.y;
            x=Mathf.Clamp(x,-1f,1f); z=Mathf.Clamp(z,-1f,1f);
            Vector3 move=controller.transform.right*x+controller.transform.forward*z;
            controller.Move((move*5.0f+Vector3.down*2f)*Time.deltaTime);
        }

        private void TryFire()
        {
            if(Time.time<nextShot || ammo<=0) return;
            nextShot=Time.time+.105f; ammo--;
            if(audioSource!=null) audioSource.Play();
            if(muzzleFlash!=null) StartCoroutine(Flash());
            if(Physics.Raycast(playerCamera.transform.position,playerCamera.transform.forward,out RaycastHit hit,90f))
            {
                var target=hit.collider.GetComponent<TrainingTarget>();
                if(target!=null){Destroy(target.gameObject);score++;}
                var fx=GameObject.CreatePrimitive(PrimitiveType.Sphere);
                fx.name="Bullet Impact"; fx.transform.position=hit.point; fx.transform.localScale=Vector3.one*.12f;
                fx.GetComponent<Renderer>().material=laneMat; Destroy(fx.GetComponent<Collider>()); Destroy(fx,1.2f);
            }
        }

        private IEnumerator Flash()
        {
            muzzleFlash.SetActive(true); yield return new WaitForSeconds(.045f); muzzleFlash.SetActive(false);
        }

        private void Reload()
        {
            if(ammo>=30 || reserveAmmo<=0) return;
            int needed=30-ammo; int load=Mathf.Min(needed,reserveAmmo);
            ammo+=load; reserveAmmo-=load;
        }
    }

    public class TrainingTarget : MonoBehaviour { }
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
            Vector2 half = rect.rect.size * .5f;
            Vector2 delta = Vector2.ClampMagnitude(local - half, Radius);
            knob.anchoredPosition = delta;
            Axis = delta / Radius;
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
        private void OnDisable() => IsHeld = false;
    }
}
