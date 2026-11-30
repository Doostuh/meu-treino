import java.awt.*;
import java.awt.image.BufferedImage;
import java.io.File;
import javax.imageio.ImageIO;

// Captura a tela do Xvfb a cada 3 s (sem precisar instalar nada no contêiner).
public class Shot {
    public static void main(String[] a) throws Exception {
        Robot r = new Robot();
        int n = Integer.parseInt(a[1]);
        for (int i = 0; i < n; i++) {
            BufferedImage img = r.createScreenCapture(new Rectangle(0, 0, 640, 700));
            ImageIO.write(img, "png", new File(String.format("%s/s%02d.png", a[0], i)));
            Thread.sleep(3000);
        }
    }
}
