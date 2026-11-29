Add-Type -AssemblyName System.Drawing
$assetRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../out/assets'))
$outputFolder = Join-Path $assetRoot 'arcform_v3'
function Write-Sheet([bool]$wire) {
    $versions = if ($wire) { @('v2','v3') } else { @('v1','v2','v3') }
    $canvas = [Drawing.Bitmap]::new((20 + 1120 * $versions.Count), 4022)
    $graphics = [Drawing.Graphics]::FromImage($canvas)
    $graphics.Clear([Drawing.Color]::FromArgb(26,29,33))
    $graphics.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $titleFont = [Drawing.Font]::new('Segoe UI',27,[Drawing.FontStyle]::Bold)
    $labelFont = [Drawing.Font]::new('Segoe UI',20,[Drawing.FontStyle]::Regular)
    $graphics.DrawString('MINE CART | Arcform modelling comparison', $titleFont,[Drawing.Brushes]::WhiteSmoke,20,15)
    $subtitle = if ($wire) { 'Final GLBs re-imported. Shaded triangles with a render-only wire overlay. Identical cameras and lighting.' } else { 'Identical cameras and lighting. v1: generated. v2: native tools. v3: dark ore heap and corrected fittings.' }
    $graphics.DrawString($subtitle,$labelFont,[Drawing.Brushes]::Silver,20,58)
    $rows = @(@('','THREE-QUARTER',1000),@('_front','FRONT',900),@('_side','SIDE',850),@('_wheel','WHEEL DETAIL',900))
    $rowY = 110
    foreach ($row in $rows) {
        $columnX = 20
        foreach ($version in $versions) {
            $graphics.DrawString(($version+' | '+$row[1]),$labelFont,[Drawing.Brushes]::WhiteSmoke,$columnX,$rowY)
            $columnX += 1120
        }
        $rowY += 42
        $columnX = 20
        foreach ($version in $versions) {
            if ($wire) {
                $folder = 'arcform_v3'
                $stem = if ($version -eq 'v2') { 'v2_mine_cart_wire' } else { 'mine_cart_wire' }
            } else {
                $folder = if ($version -eq 'v1') { 'arcform' } else { 'arcform_'+$version }
                $stem = 'mine_cart'
            }
            $frame = [Drawing.Image]::FromFile((Join-Path (Join-Path $assetRoot $folder) ($stem+$row[0]+'.png')))
            $frameX = $columnX + [int]((1100-$frame.Width)/2)
            $rectangle = [Drawing.Rectangle]::new($frameX,$rowY,$frame.Width,$frame.Height)
            $graphics.DrawImage($frame,$rectangle,0,0,$frame.Width,$frame.Height,[Drawing.GraphicsUnit]::Pixel)
            $frame.Dispose()
            $columnX += 1120
        }
        $rowY += [int]$row[2] + 20
    }
    $filename = if ($wire) { 'compare_wire.png' } else { 'compare.png' }
    $canvas.Save((Join-Path $outputFolder $filename),[Drawing.Imaging.ImageFormat]::Png)
    $overview = [Drawing.Bitmap]::new([int]($canvas.Width / 2), [int]($canvas.Height / 2))
    $overviewGraphics = [Drawing.Graphics]::FromImage($overview)
    $overviewGraphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $overviewGraphics.DrawImage($canvas, [Drawing.Rectangle]::new(0,0,$overview.Width,$overview.Height))
    $overview.Save((Join-Path $outputFolder $filename.Replace('.png','_overview.png')),[Drawing.Imaging.ImageFormat]::Png)
    $overviewGraphics.Dispose()
    $overview.Dispose()
    $graphics.Dispose()
    $canvas.Dispose()
    $titleFont.Dispose()
    $labelFont.Dispose()
    Write-Output (Join-Path $outputFolder $filename)
}
Write-Sheet $false
Write-Sheet $true

